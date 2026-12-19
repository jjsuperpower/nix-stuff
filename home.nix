{
  config,
  pkgs,
  inputs,
  ...
}:

{
  imports = [ ./home-secrets.nix ];

  # Home Manager needs a bit of information about you and the paths it should
  # manage.
  home.username = "jon";
  home.homeDirectory = "/home/jon";

  # This value determines the Home Manager release that your configuration is
  # compatible with. This helps avoid breakage when a new Home Manager release
  # introduces backwards incompatible changes.
  #
  # You should not change this value, even if you update Home Manager. If you do
  # want to update the value, then make sure to first check the Home Manager
  # release notes.
  home.stateVersion = "25.05"; # Please read the comment before changing.

  # The home.packages option allows you to install Nix packages into your
  # environment.
  home.packages = with pkgs; [
    nixfmt
    nixd
    rust-analyzer
    rustfmt
    ruff
    lldb
  ];

  programs.crush = {
    enable = true;

    skills = "${inputs.agent-skills}/skills";

    settings = {
      options.disable_default_providers = true;

      models.large = {
        model = "auto";
        provider = "biab";
      };

      providers.opencodego = {
        name = "OpenCode Go";
        base_url = "https://opencode.ai/inference/go/openai/v1";
        models = [
          {
            id = "deepseek-v4.1-flash";
            name = "DeepSeek V4.1 Flash 1214";
            pricing = {
              input = 0.15;
              output = 0.6;
            };
            context_window = 1000000;
            default_max_tokens = 384000;
            reasoning.thinking = "toggleable";
            reasoning.effort_levels = [
              {
                value = "low";
                display = "Low";
              }
              {
                value = "high";
                display = "High";
              }
              {
                value = "xhigh";
                display = "Max";
              }
            ];
            capabilities = {
              vision = true;
              audio = false;
            };
          }
          {
            id = "deepseek-v4.1-flash-fast";
            name = "DeepSeek V4.1 Flash 1214 Fast";
            pricing = {
              input = 0.3;
              output = 1.2;
            };
            context_window = 1000000;
            default_max_tokens = 384000;
            reasoning.thinking = "toggleable";
            reasoning.effort_levels = [
              {
                value = "low";
                display = "Low";
              }
              {
                value = "high";
                display = "High";
              }
              {
                value = "xhigh";
                display = "Max";
              }
            ];
            capabilities = {
              vision = true;
              audio = false;
            };
          }
          {
            id = "glm-5.3-flash";
            name = "GLM-5.3-Flash";
            pricing = {
              input = 0.15;
              output = 0.5;
            };
            context_window = 1000000;
            default_max_tokens = 131072;
            reasoning.thinking = "toggleable";
            reasoning.effort_levels = [
              {
                value = "low";
                display = "Low";
              }
              {
                value = "high";
                display = "High";
              }
              {
                value = "xhigh";
                display = "Max";
              }
            ];
            capabilities = {
              vision = true;
              audio = false;
            };
          }
        ];
      };

      providers.opencodego-anthropic = {
        name = "OpenCode Go (Anthropic API)";
        type = "messages";
        base_url = "https://opencode.ai/inference/go/anthropic/v1";
        models = [
          {
            id = "qwen3.8-flash";
            name = "Qwen3.8 Flash";
            pricing = {
              input = 0.15;
              output = 0.47;
            };
            context_window = 1000000;
            default_max_tokens = 131072;
            reasoning.thinking = "toggleable";
            reasoning.effort_levels = [
              {
                value = "low";
                display = "Low";
              }
              {
                value = "high";
                display = "High";
              }
              {
                value = "xhigh";
                display = "X-High";
              }
            ];
            capabilities = {
              vision = true;
              audio = false;
            };
          }
        ];
      };

      providers.opencodefree = {
        name = "OpenCode Free";
        base_url = "https://opencode.ai/inference/openai/v1";
        models = [
          {
            id = "amazon-ergo-1.0";
            name = "Amazon Ergo 1.0";
            pricing = {
              input = 1.1;
              output = 3.3;
            };
            context_window = 1048576;
            default_max_tokens = 131072;
            reasoning.thinking = "toggleable";
            reasoning.effort_levels = [
              {
                value = "low";
                display = "Low";
              }
              {
                value = "medium";
                display = "Medium";
              }
              {
                value = "high";
                display = "High";
              }
              {
                value = "xhigh";
                display = "X-High";
              }
            ];
            reasoning.default_effort_level = "medium";
            capabilities = {
              vision = false;
              audio = false;
            };
          }
          {
            id = "deepseek-v4.1-flash-free";
            name = "DeepSeek V4.1 Flash 1214 Free";
            pricing = {
              input = 0;
              output = 0;
            };
            context_window = 200000;
            default_max_tokens = 32000;
            reasoning.thinking = "toggleable";
            reasoning.effort_levels = [
              {
                value = "low";
                display = "Low";
              }
              {
                value = "high";
                display = "High";
              }
            ];
            capabilities = {
              vision = true;
              audio = false;
            };
          }
          {
            id = "hy4-flash-free";
            name = "Hy4 Flash Free";
            pricing = {
              input = 0;
              output = 0;
            };
            context_window = 1048576;
            default_max_tokens = 65536;
            reasoning.thinking = "toggleable";
            reasoning.effort_levels = [
              {
                value = "high";
                display = "High";
              }
            ];
            capabilities = {
              vision = true;
              audio = false;
            };
          }
        ];
      };

      providers.biab = {
        name = "BIAB";
        type = "completions";
        base_url = "https://ai.us1.boxinaboxstudios.com/v1";
        models = [
          {
            id = "auto";
            name = "Auto";
            pricing = {
              input = 0;
              output = 0;
            };
            context_window = 256000;
            default_max_tokens = 65536;
            reasoning.thinking = "toggleable";
            reasoning.effort_levels = [
              {
                value = "low";
                display = "Low";
              }
              {
                value = "high";
                display = "High";
              }
              {
                value = "xhigh";
                display = "X-High";
              }
            ];
            capabilities = {
              vision = true;
              audio = false;
            };
          }
        ];
      };

      providers.localhost = {
        name = "Localhost";
        type = "completions";
        base_url = "http://localhost:8080/v1";
        api_key = "local";
        models = [
          {
            id = "Qwen4-35B-A3B-GSQ-RCO-Q3_K";
            name = "Qwen4 35B A3B";
            pricing = {
              input = 0;
              output = 0;
            };
            context_window = 190000;
            default_max_tokens = 195000;
            reasoning.thinking = "toggleable";
            reasoning.effort_levels = [
              {
                value = "low";
                display = "Low";
              }
              {
                value = "high";
                display = "High";
              }
              {
                value = "xhigh";
                display = "X-High";
              }
            ];
            reasoning.default_effort_level = "high";
            capabilities = {
              vision = true;
              audio = false;
            };
          }
        ];
      };
    };
  };

  programs.opencode = {
    enable = true;

    settings.disabled_providers = [
      "open-web-ui"
      "opencode"
      "openai"
      "lmstudio"
      "lm-studio-l"
    ];

    settings.providers.biab = {
      name = "BIAB";
      package = "@opencode/ai/providers/openai-compatible";
      settings.baseURL = "https://ai.us1.boxinaboxstudios.com/v1";
      models.auto = {
        name = "Auto";
        capabilities.reasoning = {
          supported = true;
          effort = [
            # "low"
            "medium"
            # "high"
          ];
        };
      };
    };
  };

  # Home Manager is pretty good at managing dotfiles. The primary way to manage
  # plain files is through 'home.file'.
  home.file = {
  };

  # Home Manager can also manage your environment variables through
  # 'home.sessionVariables'. These will be explicitly sourced when using a
  # shell provided by Home Manager. If you don't want to manage your shell
  # through Home Manager then you have to manually source 'hm-session-vars.sh'
  # located at either
  #
  #  ~/.nix-profile/etc/profile.d/hm-session-vars.sh
  #
  # or
  #
  #  ~/.local/state/nix/profiles/profile/etc/profile.d/hm-session-vars.sh
  #
  # or
  #
  #  /etc/profiles/per-user/jon/etc/profile.d/hm-session-vars.sh
  #
  home.sessionVariables = {
    EDITOR = "hx";
    PATH = "$PATH:~/.cargo/bin/";
  };

  # Global shell aliases that work across all shells
  home.shellAliases = {
    # You can add additional global aliases if needed
  };

  programs.git = {
    enable = true;
    settings.user.name = "jjsuperpower";
    settings.user.email = "jjs29356@gmail.com";
  };

  programs.jujutsu = {
    enable = true;
    settings = {
      user = {
        email = "jjs29356@gmail.com";
        name = "jjsuperpower";
      };
    };
  };

  programs.starship = {
    enable = true;
    # custom settings
    settings = {
      add_newline = false;
      aws.disabled = true;
      gcloud.disabled = true;
      line_break.disabled = true;
    };
  };

  programs.fish = {
    enable = true;
    shellAliases = {
      zyp = "zypper";
      sudo = "sudo ";
      tar-c = "tar -zcvf ";
      tar-e = "tar -zxvf ";
      ls = "eza";
      find = "fd";
    };
  };

  programs.zoxide.enable = true;

  programs.helix = {
    enable = true;
    settings = {
      keys.insert.j.k = "normal_mode";
      theme = "onedark";
    };
    languages.language = [
      {
        name = "nix";
        auto-format = true;
        formatter.command = "${pkgs.nixfmt}/bin/nixfmt";
        language-servers = [ "nixd" ];
      }
      {
        name = "rust";
        auto-format = true;
        formatter.command = "${pkgs.rustfmt}/bin/rustfmt";
        language-servers = [ "rust-analyzer" ];
      }
      {
        name = "python";
        auto-format = true;
        formatter.command = "${pkgs.ruff}/bin/ruff";
        language-servers = [ "ruff" ];
      }
    ];
    languages.language-server = {
      nixd.command = "${pkgs.nixd}/bin/nixd";
      rust-analyzer.command = "${pkgs.rust-analyzer}/bin/rust-analyzer";
      ruff.command = "${pkgs.ruff}/bin/ruff";
    };
  };

  programs.home-manager.enable = true;
}
