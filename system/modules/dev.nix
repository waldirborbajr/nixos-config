# system/modules/dev.nix
#
# Toolchains de desenvolvimento, uma por linguagem/serviço, cada uma
# opt-in via development.languages.<nome>.enable. Era uma pasta
# (system/modules/dev/*.nix, um arquivo por linguagem); achatado num
# arquivo só pra bater com a estrutura de referência — o conteúdo de
# cada linguagem é literalmente o mesmo, só perdeu a pasta.
{
  config,
  lib,
  pkgs,
  ...
}: {
  options.development.languages = {
    nix.enable = lib.mkEnableOption "Nix development tooling";
    go.enable = lib.mkEnableOption "Go development tooling";
    python.enable = lib.mkEnableOption "Python development tooling";
    rust.enable = lib.mkEnableOption "Rust development tooling";
    lua.enable = lib.mkEnableOption "Lua development tooling";
    arduino.enable = lib.mkEnableOption "Arduino development tooling";
    latex.enable = lib.mkEnableOption "LaTeX/Typst development tooling";
    postgresql.enable = lib.mkEnableOption "PostgreSQL development tooling";
    mariadb.enable = lib.mkEnableOption "MariaDB development tooling";
    mongodb.enable = lib.mkEnableOption "MongoDB development tooling";
    ferretdb.enable = lib.mkEnableOption "FerretDB development tooling";
    sqlite.enable = lib.mkEnableOption "SQLite development tooling";
  };

  config = lib.mkMerge [
    # ==================== BASE (só se ALGUMA linguagem estiver ativa) ====
    # Ferramentas comuns a todos os ambientes de desenvolvimento — mas
    # só entram se pelo menos um development.languages.*.enable = true.
    # Com tudo desligado (ex.: host que não quer nenhuma toolchain),
    # nada daqui instala. Os blocos de linguagem abaixo declaram só o
    # que é específico daquele ambiente, em cima desta base.
    (lib.mkIf (lib.any (l: l.enable) (lib.attrValues config.development.languages)) {
      environment.systemPackages = with pkgs; [
        # C/C++ / build foundation
        gcc
        glibc
        clang
        cmake
        libtool
        gnumake
        sdbus-cpp

        # Build/development helpers
        pkg-config
        openssl
        zlib
        jq
        just # command runner (justfile) — ferramenta genérica de dev

        # Source/code navigation
        fd

        # Debugging / tracing
        gdb
        lldb
        valgrind
        strace
        ltrace
        graphviz

        # File watching / automation
        watchexec

        # Hardware information useful during development.
        pciutils
      ];
    })

    (lib.mkIf config.development.languages.nix.enable {
      # Nix language tooling: language servers and formatter.
      # These are intentionally kept out of the global NixOS package set.
      environment.systemPackages = with pkgs; [
        nixd
        nil
        alejandra
      ];
    })

    (lib.mkIf config.development.languages.go.enable {
      # Somente ferramentas específicas do ecossistema Go.
      environment.systemPackages = with pkgs; [
        go_1_25
        gopls
        gotools
        gomodifytags
        gotests
        gore
        gofumpt
        golangci-lint
        golangci-lint-langserver
        go-task
        air
        goreleaser
        impl
        delve
      ];
    })

    (lib.mkIf config.development.languages.python.enable {
      # Somente Python e ferramentas específicas do ecossistema Python.
      # uv2nix/pyproject-nix continua sendo responsabilidade dos devshells
      # por projeto; aqui instalamos as ferramentas que precisam estar
      # disponíveis no ambiente de desenvolvimento geral.
      environment.systemPackages = with pkgs; [
        python313
        uv
        python313Packages.python-lsp-server
        black
        ruff
      ];
    })

    (lib.mkIf config.development.languages.rust.enable {
      # ════════════════════════════════════════════════════════════════
      #  Rust Toolchain — Sincronizado via rust-bin (rust-overlay)
      #
      #  IMPORTANTE: NÃO use `rustc`, `cargo`, `rust-analyzer`, `rustfmt`,
      #  `clippy` individualmente do nixpkgs! Use APENAS o `rust-bin`
      #  abaixo. Caso contrário, o `rust-analyzer` do nixpkgs (antigo)
      #  sobrescreve o do rust-overlay, causando o bug "cannot index
      #  into &[i32]".
      # ════════════════════════════════════════════════════════════════
      environment.systemPackages = with pkgs; [
        # ── Toolchain unificado (ÚNICA fonte de rustc/cargo/rust-analyzer) ──
        (rust-bin.stable.latest.default.override {
          extensions = [
            "rust-src" # Código-fonte da std
            "rust-analyzer" # LSP (VERSÃO SINCRONIZADA!)
            "rustfmt" # Formatador
            "clippy" # Linter
          ];
          # Targets extras: a biblioteca `core` de cada target fica no toolchain.
          targets = [
            "aarch64-unknown-linux-gnu"
            "aarch64-unknown-linux-musl"
          ];
        })

        # ── Ferramentas do ecossistema Rust (NÃO são parte do toolchain) ──
        cargo-edit
        cargo-watch
        cargo-make
        cargo-nextest
        cargo-tarpaulin
        cargo-audit
        cargo-outdated
        bacon
        git-cliff # changelog a partir de commits convencionais

        # ── Aceleração de build / link ────────────────────────────────
        mold
        sccache
        llvmPackages.bintools

        # ── Linker cruzado p/ aarch64-unknown-linux-gnu (rppal/rasplab) ─
        # O cargo do projeto procura `aarch64-linux-gnu-gcc`; o nixpkgs expõe o
        # cross-gcc como `aarch64-unknown-linux-gnu-gcc` (pkgsCross). Wrapper faz a ponte.
        (pkgs.writeShellScriptBin "aarch64-linux-gnu-gcc" ''
          exec ${pkgs.pkgsCross.aarch64-multiplatform.stdenv.cc}/bin/aarch64-unknown-linux-gnu-gcc "$@"
        '')
        # g++ / ar / ranlib no mesmo padrão: o llama.cpp (cmake, C++) usa
        # `aarch64-linux-gnu-g++` e deriva ar/ranlib do mesmo prefixo.
        (pkgs.writeShellScriptBin "aarch64-linux-gnu-g++" ''
          exec ${pkgs.pkgsCross.aarch64-multiplatform.stdenv.cc}/bin/${pkgs.pkgsCross.aarch64-multiplatform.stdenv.cc.targetPrefix}g++ "$@"
        '')
        (pkgs.writeShellScriptBin "aarch64-linux-gnu-ar" ''
          exec ${pkgs.pkgsCross.aarch64-multiplatform.stdenv.cc.bintools}/bin/${pkgs.pkgsCross.aarch64-multiplatform.stdenv.cc.targetPrefix}ar "$@"
        '')
        (pkgs.writeShellScriptBin "aarch64-linux-gnu-ranlib" ''
          exec ${pkgs.pkgsCross.aarch64-multiplatform.stdenv.cc.bintools}/bin/${pkgs.pkgsCross.aarch64-multiplatform.stdenv.cc.targetPrefix}ranlib "$@"
        '')

        # ── Compilador C + linker + ar para aarch64-unknown-linux-musl ──
        # Raspberry Pi 3 com binário estático (sem interpretador dinâmico).
        # Usado pelo `ring` (build script com cc) e pelo linker do alvo musl.
        (pkgs.writeShellScriptBin "aarch64-linux-musl-gcc" ''
          exec ${pkgs.pkgsCross.aarch64-multiplatform-musl.stdenv.cc}/bin/${pkgs.pkgsCross.aarch64-multiplatform-musl.stdenv.cc.targetPrefix}gcc "$@"
        '')
        (pkgs.writeShellScriptBin "aarch64-linux-musl-ar" ''
          exec ${pkgs.pkgsCross.aarch64-multiplatform-musl.stdenv.cc.bintools}/bin/${pkgs.pkgsCross.aarch64-multiplatform-musl.stdenv.cc.targetPrefix}ar "$@"
        '')

        # ── ESP32 (desativado — não está funcionando) ──
        # espup # instala o toolchain ESP (xtensa/riscv) via rustup
        # rustup só para toolchains extras (esp via espup). Wrapper bloqueia
        # instalar stable/beta/nightly: o toolchain padrão é o rust-bin do Nix.
        # (pkgs.writeShellScriptBin "rustup" ''
        # case "$*" in
        # "default stable"*|"default beta"*|"default nightly"*|"toolchain install stable"*|"toolchain install beta"*|"toolchain install nightly"*|"update"*)
        # echo "rustup: bloqueado — o toolchain padrão vem do Nix (rust-bin)." >&2
        # echo "Use o toolchain do Nix ou 'espup install' para o toolchain esp." >&2
        # exit 1 ;;
        # esac
        # exec ${pkgs.rustup}/bin/rustup "$@"
        # '')
        # esptool # flash via python (esptool.py / esptool)
        # espflash # flash nativo em Rust, alternativa ao esptool

        # ── Headers + openssl.pc (equivalente ao libssl-dev do Ubuntu) ──
        # openssl "puro" não traz o .pc; o output .dev traz.
        openssl.dev

        # ── Libs nativas de GUI/teclado/tela (winit, egui, enigo, screenshots) ──
        # Lib (runtime) + .dev (headers + .pc) de cada uma.
        libxcb
        libxcb.dev
        xdotool # libxdo (enigo)
        libx11
        libx11.dev
        libxkbcommon
        libxkbcommon.dev
        wayland
        wayland.dev
        dbus
        dbus.dev
        libGL
        libGL.dev
      ];

      # ── Variáveis de ambiente ──────────────────────────────────────
      environment.variables = {
        # RUSTFLAGS = lib.concatStringsSep " " (
        #   ["-C link-arg=-fuse-ld=mold"]
        #   ++ map (d: "-C link-arg=-L${d}") [
        #     "${pkgs.libxcb}/lib"
        #     "${pkgs.libxcb.dev}/lib"
        #     "${pkgs.xdotool}/lib"
        #     "${pkgs.libx11}/lib"
        #     "${pkgs.libxkbcommon}/lib"
        #     "${pkgs.wayland}/lib"
        #     "${pkgs.dbus}/lib"
        #     "${pkgs.libGL}/lib"
        #     "${pkgs.openssl}/lib"
        #   ]
        # );
        # RUSTC_WRAPPER = "${pkgs.sccache}/bin/sccache";
        CARGO_TERM_COLOR = "always";
        CARGO_TERM_HYPERLINKS = "false";

        # ── Build cruzado para aarch64-unknown-linux-musl (Raspberry Pi 3) ──
        # cc-rs (usado pelo ring e outros build scripts) e linker do cargo.
        CC_aarch64_unknown_linux_musl = "aarch64-linux-musl-gcc";
        AR_aarch64_unknown_linux_musl = "aarch64-linux-musl-ar";
        CARGO_TARGET_AARCH64_UNKNOWN_LINUX_MUSL_LINKER = "aarch64-linux-musl-gcc";

        # openssl-sys no build cruzado (--target aarch64): precisa do OpenSSL do
        # TARGET, não do host. Variáveis com sufixo de target só valem para esse alvo.
        OPENSSL_LIB_DIR_aarch64_unknown_linux_gnu = "${pkgs.pkgsCross.aarch64-multiplatform.openssl.out}/lib";
        OPENSSL_INCLUDE_DIR_aarch64_unknown_linux_gnu = "${pkgs.pkgsCross.aarch64-multiplatform.openssl.dev}/include";
        # Faz o pkg-config (e o openssl-sys) achar openssl.pc fora do nix build
        PKG_CONFIG_PATH = lib.makeSearchPath "lib/pkgconfig" [
          pkgs.openssl.dev
          pkgs.libxcb.dev
          pkgs.libx11.dev
          pkgs.libxkbcommon.dev
          pkgs.wayland.dev
          pkgs.dbus.dev
          pkgs.libGL.dev
        ];
        # Runtime (dlopen): winit/eframe carregam wayland, xkbcommon e GL em
        # tempo de execução. O ld.so do NixOS não procura em /run/current-system,
        # então essas libs precisam estar no LD_LIBRARY_PATH.
        LD_LIBRARY_PATH = lib.makeLibraryPath [
          pkgs.wayland
          pkgs.libxkbcommon
          pkgs.libGL
          pkgs.libx11
          pkgs.libxcursor
          pkgs.libxi
          pkgs.libxrandr
        ];
        # Linker (mold/cc) precisa achar libxcb.so, libx11.so etc. — o link
        # sem versão nem sempre está no output .dev. Cobre lib e dev.
        LIBRARY_PATH = lib.makeSearchPath "lib" [
          pkgs.libxcb
          pkgs.xdotool
          pkgs.libx11
          pkgs.libxkbcommon
          pkgs.wayland
          pkgs.dbus
          pkgs.libGL
          pkgs.openssl
        ];
      };
    })

    (lib.mkIf config.development.languages.lua.enable {
      environment.systemPackages = with pkgs; [
        lua5_4
        luajit
        luarocks
        lua-language-server
        stylua
        selene
      ];
    })

    (lib.mkIf config.development.languages.arduino.enable {
      environment.systemPackages = with pkgs; [
        arduino-cli
        avrdude
      ];
    })

    (lib.mkIf config.development.languages.latex.enable {
      environment.systemPackages = with pkgs; [
        texlive.combined.scheme-full
        tex-fmt
        typst
        tinymist
        zathura
        sioyek
        entr
        just
      ];
    })

    (lib.mkIf config.development.languages.postgresql.enable {
      services.postgresql = {
        enable = lib.mkDefault false;
        package = pkgs.postgresql_16;
        ensureDatabases = ["dev"];
        authentication = ''
          local all all trust
          host all all 127.0.0.1/32 trust
        '';
        settings = {
          log_statement = "all";
          fsync = false;
          synchronous_commit = false;
        };
        extensions = ps:
          with ps; [
            pgvector
            pg_uuidv7
          ];
      };

      environment.systemPackages = with pkgs; [
        postgresql
        pgcli
      ];
    })

    (lib.mkIf config.development.languages.mariadb.enable {
      services.mysql = {
        enable = lib.mkDefault false;
        package = pkgs.mariadb;
        ensureDatabases = ["dev"];
        ensureUsers = [
          {
            name = "root";
            ensurePermissions = {
              "*.*" = "ALL PRIVILEGES";
            };
          }
        ];
        settings = {
          mysqld = {
            skip-networking = false;
            bind-address = "127.0.0.1";
            port = 3306;
          };
        };
      };

      environment.systemPackages = with pkgs; [
        mariadb
        mycli
      ];
    })

    (lib.mkIf config.development.languages.mongodb.enable {
      services.mongodb = {
        enable = lib.mkDefault false;
        package = pkgs.mongodb;
        bind_ip = "127.0.0.1";
        dbpath = "/var/lib/mongodb";
      };

      environment.systemPackages = with pkgs; [
        mongosh
        mongodb
      ];
    })

    (lib.mkIf config.development.languages.ferretdb.enable {
      environment.systemPackages = with pkgs; [
        ferretdb
        mongosh
      ];
    })

    (lib.mkIf config.development.languages.sqlite.enable {
      environment.systemPackages = with pkgs; [
        sqlite
        sqlite-analyzer
      ];
    })
  ];
}
