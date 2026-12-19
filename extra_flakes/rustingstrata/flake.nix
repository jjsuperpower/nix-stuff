{
  description = "Standalone RustingStrata serve: crane + nightly rust build the engine, the Qwen4 GGUF is fetched from Hugging Face";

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

      # ISTA-DASLab/Qwen4-35B-A3B-GSQ-RCO-GGUF, Q4_K_S split into two parts plus the vision projector.
      # The second shard is the repo's BF16 ngram model, renamed to the split pattern the loader expects.
      # Hashes are the LFS content sha256 from the repo API, as sha256 SRI.
      modelRepo = "ISTA-DASLab/Qwen4-35B-A3B-GSQ-RCO-GGUF";
      firstModel = "Qwen4-35B-A3B-GSQ-RCO-Q4_K_S-00001-of-00002.gguf";
      secondModel = "Qwen4-35B-A3B-GSQ-RCO-Q4_K_S-00002-of-00002.gguf";
      mmprojModel = "mmproj-Qwen4-35B-A3B-BF16.gguf";

      mkModel =
        pkgs:
        let
          fetchModel =
            name: path: hash:
            pkgs.fetchurl {
              inherit name hash;
              url = "https://huggingface.co/${modelRepo}/resolve/main/${path}";
            };
        in
        (pkgs.linkFarm "qwen4-35b-a3b-gsq-rco-q4-k-s" [
          {
            name = firstModel;
            path = fetchModel firstModel firstModel "sha256-EXb4DNwEpYHOhJBAUhfumBEv2W/sSI0C2L1tT0OQ83Q=";
          }
          {
            name = secondModel;
            path =
              fetchModel secondModel "ngram/Qwen4-35B-A3B-ngram-BF16.gguf"
                "sha256-esrFnMG8YNcCuFy5m+6B+ZEqARuR5gUfg2r11F9wrUk=";
          }
          {
            name = mmprojModel;
            path = fetchModel mmprojModel mmprojModel "sha256-k9JtsckF6n/gY1zYX/diLEd7lNxdb74/mSahStEj1po=";
          }
        ]).overrideAttrs
          (old: {
            meta = {
              description = "Qwen4-35B-A3B-GSQ-RCO Q4_K_S GGUF (second shard is the ngram model) with the vision projector";
              # nixpkgs refuses to evaluate anything without an explicit license tag, even for a bundle
              # of its own fetchurl outputs. The weights' own terms come from the Hugging Face repo.
              license = pkgs.lib.licenses.unfreeRedistributable;
            };
          });

      # Nightly toolchain through the rust overlay; the crate asks for 1.95, nightly is comfortably past it.
      mkRust = pkgs: pkgs.rust-bin.selectLatestNightlyWith (t: t.default);

      # A store build must run on any CPU of its architecture, so the repo's -C target-cpu=native in
      # .cargo/config.toml has to go. x86-64-v3 is the floor the upstream Dockerfile uses (AVX2 and up);
      # on other architectures a generic build is the safe default.
      # One flat string: cargo splits RUSTFLAGS itself, so quoting each token would corrupt it.
      mkRustFlags =
        pkgs:
        if pkgs.stdenv.hostPlatform.isLinux && pkgs.stdenv.hostPlatform.isx86_64 then
          "-C target-cpu=x86-64-v3"
        else
          "";

      mkStrata =
        pkgs:
        let
          craneLib = (crane.mkLib pkgs).overrideToolchain (mkRust pkgs);
          src = pkgs.lib.cleanSourceWith {
            src = rustingstrata;
            filter = path: type: !(pkgs.lib.hasInfix "/.cargo/" path);
          };
          cargoToml = craneLib.crateNameFromCargoToml { inherit src; };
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
            version = cargoToml.version;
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
          inherit (pkgs.lib) optionalString optionals;
          isLinux = pkgs.stdenv.hostPlatform.isLinux;
          hasRocm = isLinux && pkgs.stdenv.hostPlatform.isx86_64;
          gpu =
            with pkgs;
            [
              vulkan-loader
              mesa
            ]
            ++ optionals hasRocm (
              with pkgs.rocmPackages;
              [
                clr
                hipblas
              ]
            );
          rocmPath = optionalString hasRocm "${pkgs.rocmPackages.clr}";
          loaderPathVar =
            if pkgs.stdenv.hostPlatform.isDarwin then "DYLD_LIBRARY_PATH" else "LD_LIBRARY_PATH";
        in
        {
          inherit gpu rocmPath loaderPathVar;
          libraryPath = pkgs.lib.makeLibraryPath gpu;
        };

      mkApp =
        { pkgs }:
        let
          strata = mkStrata pkgs;
          model = mkModel pkgs;
          runtime = mkRuntime pkgs;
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
            export ${runtime.loaderPathVar}="${runtime.libraryPath}''${${runtime.loaderPathVar}:+:${runtime.loaderPathVar}}"
            if [ -n "${runtime.rocmPath}" ]; then
              export ROCM_PATH="${runtime.rocmPath}''${ROCM_PATH:+:$ROCM_PATH}"
              export HIP_PATH="$ROCM_PATH"
            fi

            ## Exporting the KV helps quite a bit with speed, as it adds about 1500-2000 extra experts on the card
            export STRATA_KV_HOST=all
            export STRATA_DIRECT_ROWS=0
            export STRATA_VISION_CPU=1
            # export STRATA_CHUNK_MIN=512
            # export STRATA_CHUNK_MAX=2048
            export STRATA_KV_GROW_MOE=1
            exec ${strata}/bin/rustingstrata serve \
              --model "''${STRATA_MODEL:-${model}/${firstModel}}" \
              --mmproj "''${STRATA_MMPROJ:-${model}/${mmprojModel}}" \
              --backend "''${STRATA_BACKEND:-hip}" \
              --prompt-cache ~/.cache/rusting_strata/kv_cache \
              --gpu \
              --ctx "''${STRATA_CTX:-262144}" \
              --kv q4 \
              --top-p 0.95 \
              --top-k 20 \
              --min-p 0.0 \
              --pin \
              --auto-unload 600 \
              --threads 12 \
              --parallel 1 \
              --cache-ram "''${STRATA_CACHE_RAM:-8192}" \
              --mtp 2 \
              --chunk "''${STRATA_CHUNK:-2600}" \
              --short 32 \
              --allowed-hosts "''${STRATA_ALLOWED_HOSTS:-192.168.10.193}" \
              --addr "''${STRATA_ADDR:-0.0.0.0:8080}" "$@"
              # --prefill-cpu \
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

      devShells = forAllSystems (
        pkgs:
        let
          runtime = mkRuntime pkgs;
        in
        {
          default = pkgs.mkShell {
            packages =
              with pkgs;
              [
                (mkRust pkgs)
                shaderc
              ]
              ++ runtime.gpu;
            ${runtime.loaderPathVar} = runtime.libraryPath;
          };
        }
      );
    };
}
