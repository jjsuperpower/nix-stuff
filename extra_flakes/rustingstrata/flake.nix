{
  description = "Standalone RustingStrata serve: crane + nightly rust build the engine, the Swift-Qwen4 GGUF is fetched from Hugging Face";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  inputs.rust-overlay.url = "github:oxalica/rust-overlay";
  inputs.rust-overlay.inputs.nixpkgs.follows = "nixpkgs";
  inputs.crane.url = "github:ipetkov/crane";

  # The engine source comes from GitHub, so this flake works from any directory.
  inputs.rustingstrata = {
    url = "github:RustingStudio/RustingStrata";
    flake = false;
  };

  outputs =
    {
      self,
      nixpkgs,
      rust-overlay,
      crane,
      rustingstrata,
    }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "x86_64-darwin"
        "aarch64-darwin"
      ];
      forAllSystems =
        f:
        nixpkgs.lib.genAttrs systems (
          system:
          f (
            import nixpkgs {
              inherit system;
              overlays = [ rust-overlay.overlays.default ];
              # Only the fetched GGUF needs this; the weights ship under the upstream repo's terms, so
              # nixpkgs has no SPDX tag for them. Scoped to this flake's pkgs, not the user's config.
              config.allowUnfree = true;
            }
          )
        );

      # ukisai/Swift-Qwen4-35B-A3B-GSQ-RCO-GGUF, IQ3_XXS split into two parts plus the vision projector.
      # The hashes are the LFS oids from the repo's SHA256SUMS, as sha256 SRI.
      modelRepo = "ukisai/Swift-Qwen4-35B-A3B-GSQ-RCO-GGUF";
      modelFiles = {
        "Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS-00001-of-00002.gguf" =
          "sha256-8WvCvS/smNG5FXkg59As16p6pfbX+pUNl+WgLKPsGow=";
        "Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS-00002-of-00002.gguf" =
          "sha256-esrFnMG8YNcCuFy5m+6B+ZEqARuR5gUfg2r11F9wrUk=";
        "mmproj-Qwen4-35B-A3B-BF16.gguf" = "sha256-k9JtsckF6n/gY1zYX/diLEd7lNxdb74/mSahStEj1po=";
      };

      # Each file is fetched by its own fixed-output derivation (fetchurl), so the download and its
      # hash check happen at build time, before anything here touches the data. symlinkJoin would not
      # do: it runs lndir, which requires directories, and these are 15-41 GB plain files.
      mkModel =
        pkgs:
        let
          fetched = pkgs.lib.mapAttrs (
            name: hash:
            pkgs.fetchurl {
              url = "https://huggingface.co/${modelRepo}/resolve/main/${name}";
              inherit hash;
            }
          ) modelFiles;
          names = pkgs.lib.attrNames modelFiles;
          first = builtins.elemAt names 0;
          mmproj = builtins.elemAt names 2;
        in
        pkgs.stdenvNoCC.mkDerivation {
          name = "swift-qwen4-35b-a3b-gsq-rco-iq3-xs";
          unpackPhase = "true";
          buildPhase = "true";
          installPhase = ''
            runHook preInstall
            mkdir -p $out
            # Every part keeps its original name: the loader derives the sibling shards by pattern,
            # so an alias like model.gguf would lose the -0000N-of-M tag it needs.
            ${pkgs.lib.concatMapStringsSep "\n" (name: "ln -s ${fetched.${name}} $out/${name}") names}
            runHook postInstall
          '';
          # Nothing reads the shards until the server starts, so check the store paths are complete.
          # Symlink resolution only: reading 56 GB back would be wasteful, fetchurl already checked hashes.
          installCheckPhase = ''
            runHook preInstallCheck
            ${pkgs.lib.concatMapStringsSep "\n" (name: ''
              [ -e "$out/${name}" ] || { echo "missing or truncated: ${name}" >&2; exit 1; }
            '') names}
            runHook postInstallCheck
          '';
          doInstallCheck = true;
          passthru = {
            inherit fetched first mmproj;
          };
          meta = {
            description = "Swift-Qwen4-35B-A3B-GSQ-RCO IQ3_XXS GGUF with the vision projector";
            # nixpkgs refuses to evaluate anything without an explicit license tag, even for a bundle
            # of its own fetchurl outputs. The weights' own terms come from the Hugging Face repo.
            license = pkgs.lib.licenses.unfreeRedistributable;
          };
        };

      # Nightly toolchain through the rust overlay; the crate asks for 1.95, nightly is comfortably past it.
      mkRust =
        pkgs:
        let
          toolchain = pkgs.rust-bin.selectLatestNightlyWith (t: t.default);
        in
        toolchain;

      # A store build must run on any CPU of its architecture, so the repo's -C target-cpu=native in
      # .cargo/config.toml has to go. x86-64-v3 is the floor the upstream Dockerfile uses (AVX2 and up);
      # on other architectures a generic build is the safe default.
      # One flat string: cargo splits RUSTFLAGS itself, so quoting each token would corrupt it.
      mkRustFlags = pkgs: if pkgs.stdenv.hostPlatform.isx86_64 then "-C target-cpu=x86-64-v3" else "";

      mkStrata =
        pkgs:
        let
          craneLib = (crane.mkLib pkgs).overrideToolchain (mkRust pkgs);
          src = pkgs.lib.cleanSourceWith {
            src = rustingstrata;
            filter = path: type: !(pkgs.lib.hasInfix "/.cargo/" path);
          };
          commonArgs = {
            inherit src;
            # tokenizers' onig feature needs oniguruma headers at build time; pkg-config finds them.
            nativeBuildInputs = with pkgs; [
              pkg-config
            ];
            buildInputs = with pkgs; [
              oniguruma
            ];
            # The engines dlopen their GPU runtimes, so no CUDA toolkit or Vulkan SDK is needed to build.
            doCheck = false;
          };
        in
        craneLib.buildPackage (
          commonArgs
          // {
            pname = "rustingstrata";
            version = "1.8.5";
            # crane already passes --release for buildPackage; the release profile is the default there.
            CARGO_PROFILE_RELEASE_DEBUG = 0;
            RUSTFLAGS = mkRustFlags pkgs;
          }
        );

      # ROCm and Vulkan are Linux-only; the drivers themselves come from the host. The engine dlopens
      # libamdhip64/libhiprtc/libvulkan by name, so the store paths only need to be on the loader path.
      mkRuntime =
        pkgs:
        let
          inherit (pkgs.lib) optionalString;
          gpu =
            with pkgs;
            [
              vulkan-loader
              mesa
            ]
            ++ optionalString pkgs.stdenv.hostPlatform.isLinux (
              with pkgs.rocmPackages;
              [
                clr
                hipblas
              ]
            );
          rocmPath = optionalString pkgs.stdenv.hostPlatform.isLinux "${pkgs.rocmPackages.clr}";
        in
        {
          inherit gpu rocmPath;
          libraryPath = pkgs.lib.makeLibraryPath gpu;
        };

      mkApp =
        { pkgs }:
        let
          strata = mkStrata pkgs;
          model = mkModel pkgs;
          runtime = mkRuntime pkgs;
          # The shards must be named as the loader expects them, so --model gets the real first part.
          first = model.passthru.first;
          mmproj = model.passthru.mmproj;
        in
        pkgs.stdenv.mkDerivation {
          pname = "rustingstrata-serve";
          version = strata.version;
          unpackPhase = "true";
          buildPhase = "true";
          # dontBuild would skip buildPhase entirely; writing into $out belongs in installPhase anyway.
          installPhase = ''
            runHook preInstall
            mkdir -p $out/bin
            cat > $out/bin/rustingstrata-serve <<'EOF'
            #!${pkgs.runtimeShell}
            set -euo pipefail
            mkdir -p ~/.cache/rusting_strata/kv_cache
            export LD_LIBRARY_PATH="${runtime.libraryPath}''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
            export ROCM_PATH="${runtime.rocmPath}''${ROCM_PATH:+:$ROCM_PATH}"
            export HIP_PATH="$ROCM_PATH"
            exec ${strata}/bin/rustingstrata serve \
              --model "''${STRATA_MODEL:-${model}/${first}}" \
              --mmproj "''${STRATA_MMPROJ:-${model}/${mmproj}}" \
              --backend "''${STRATA_BACKEND:-hip}" \
              --gpu \
              --ctx "''${STRATA_CTX:-131072}" \
              --kv q4 \
              --top-p 0.95 --top-k 20 --min-p 0.0 \
              --pin --threads "''${STRATA_THREADS:-12}" \
              --jinja \
              --parallel 1 \
              --cache-ram "''${STRATA_CACHE_RAM:-8192}" \
              --prompt-cache ~/.cache/rusting_strata/kv_cache \
              --mtp 2 \
              --chunk "''${STRATA_CHUNK:-4096}" \
              --short 32 \
              --allowed-hosts "''${STRATA_ALLOWED_HOSTS:-0.0.0.0}" \
              --addr "''${STRATA_ADDR:-0.0.0.0:8080}" "$@"
            EOF
            chmod +x $out/bin/rustingstrata-serve
            runHook postInstall
          '';
          meta.mainProgram = "rustingstrata-serve";
        };
    in
    {
      packages = forAllSystems (pkgs: {
        default = mkStrata pkgs;
        serve = mkApp { inherit pkgs; };
        model = mkModel pkgs;
      });

      # `nix run` with no output name lands on the server.
      apps = forAllSystems (pkgs: {
        default = {
          type = "app";
          program = "${mkApp { inherit pkgs; }}/bin/rustingstrata-serve";
        };
      });

      devShells = forAllSystems (pkgs: {
        default = pkgs.mkShell {
          packages =
            with pkgs;
            [
              (mkRust pkgs)
              shaderc
            ]
            ++ (mkRuntime pkgs).gpu;
          LD_LIBRARY_PATH = (mkRuntime pkgs).libraryPath;
        };
      });
    };
}
