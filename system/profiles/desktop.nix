# system/profiles/desktop.nix
#
# Sessão gráfica niri, completa: compositor, greetd/regreet, portal XDG,
# áudio (PipeWire) e os quirks de hardware (nix-ld, bluetooth) que valem
# pra qualquer host com sessão gráfica. Junta o que antes eram
# modules/desktop_niri.nix + audio.nix + hardware_quirks.nix — sem
# sobreposição de opções entre os três, fusão literal.
#
# TUDO que depende de tela gráfica vive aqui, não em base.nix — mesma
# separação do ulyssecrn/nixos-config, pra um host sem tela (só
# system/profiles/base.nix) não puxar nada disso.
{pkgs, ...}: {
  # ==================== REGREET DIRS (tmpfiles) ====================
  # Movido de system/profiles/base.nix: depende do usuário `greeter`
  # abaixo, que só existe com services.greetd ligado.
  systemd.tmpfiles.rules = [
    "d /var/log/regreet 0755 greeter greeter -"
    "d /var/cache/regreet 0755 greeter greeter -"
    "d /var/lib/regreet 0755 greeter greeter -"
  ];

  # ==================== SECURITY / SESSION ====================
  # Movido de system/profiles/base.nix (polkit agent gráfico, lock screen,
  # keyring de sessão — nada disso faz sentido sem tela).
  security.polkit.enable = true;
  security.soteria.enable = true;
  security.pam.services.swaylock = {};
  services.gnome.gnome-keyring.enable = true;

  users.users.greeter.extraGroups = [
    "video"
    "input"
    "render"
  ];

  # ==================== LOGIN BACKGROUND (runtime) ====================
  # Pega o primeiro wallpapers/login.* do checkout local (ex.: login.jpg,
  # login.png) e copia para /var/lib/regreet/background. Se não existir,
  # o regreet usa o fundo padrão. Roda a cada `nixos-rebuild switch`.
  system.activationScripts.regreetBackground = {
    deps = ["users"];
    text = let
      repo = "/home/borba/nixos-config/wallpapers";
    in ''
      mkdir -p /var/lib/regreet
      src=$(ls ${repo}/login.* 2>/dev/null | head -n1 || true)
      if [ -n "$src" ]; then
        install -m644 "$src" /var/lib/regreet/background
      fi
    '';
  };

  # ==================== NIRI ====================
  programs.niri.enable = true;

  # ==================== GREETD + REGREET ====================
  services.greetd.enable = true;

  services.displayManager.regreet = {
    enable = true;

    theme = {
      name = "Catppuccin-Mocha-Standard-Mauve-Dark";
      package = pkgs.catppuccin-gtk.override {
        accents = ["mauve"];
        size = "standard";
        tweaks = [];
        variant = "mocha";
      };
    };

    iconTheme = {
      name = "Papirus-Dark";
      package = pkgs.symlinkJoin {
        name = "papirus-catppuccin-mauve";
        paths = [
          pkgs.papirus-icon-theme
          (pkgs.catppuccin-papirus-folders.override {
            accent = "mauve";
            flavor = "mocha";
          })
        ];
      };
    };

    cursorTheme = {
      name = "Catppuccin-Mocha-Mauve-Cursors";
      package = pkgs.catppuccin-cursors.mochaMauve;
    };

    font = {
      name = "JetBrainsMono Nerd Font";
      size = 12;
    };

    cageArgs = ["-s"];

    settings = {
      GTK = {
        application_prefer_dark_theme = true;
        theme_name = "Catppuccin-Mocha-Standard-Mauve-Dark";
        icon_theme_name = "Papirus-Dark";
        cursor_theme_name = "Catppuccin-Mocha-Mauve-Cursors";
        font_name = "JetBrainsMono Nerd Font 12";
      };

      # Copiado em runtime por system.activationScripts.regreetBackground.
      # Não referencia o arquivo pelo flake: wallpapers/ é ignorado no git,
      # e o flake só enxerga arquivos rastreados.
      background = {
        path = "/var/lib/regreet/background";
        fit = "Fill";
      };
    };
  };

  services.displayManager.defaultSession = "niri";
  services.power-profiles-daemon.enable = true;

  # Perfil padrão "balanced" a cada boot (PPD não tem opção declarativa de default).
  systemd.services.power-profile-default = {
    description = "Define o perfil de energia padrão (balanced)";
    wantedBy = ["multi-user.target"];
    after = ["power-profiles-daemon.service"];
    requires = ["power-profiles-daemon.service"];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${pkgs.power-profiles-daemon}/bin/powerprofilesctl set balanced";
    };
  };

  # Escalonador sched_ext (lavd) — exige kernel com sched_ext (linuxPackages_latest já tem).
  services.scx-loader = {
    enable = true;
    config.default_sched = "scx_lavd";
  };

  # Kernel com preempção total (latência de desktop).
  boot.kernelParams = ["preempt=full"];
  programs.dconf.enable = true;

  # ==================== IMPRESSÃO / DESCOBERTA NA REDE ====================
  services.printing.enable = true;
  services.avahi.enable = true;
  services.avahi.nssmdns4 = true;

  # direnv: só HM (home/modules/shell.nix) — tem nix-direnv + integração
  # com zsh de verdade. Um programs.direnv aqui seria redundante.

  # ==================== XDG DESKTOP PORTAL ====================
  # niri não tem DE por trás dele, então precisa de um backend de portal
  # explícito. gnome = screen share/gravação; gtk = file chooser de apps
  # sandboxed/Electron.
  xdg.portal = {
    enable = true;
    extraPortals = with pkgs; [
      xdg-desktop-portal-gnome
      xdg-desktop-portal-gtk
    ];
    config.common.default = ["gnome"];
  };

  # ==================== ÁUDIO (PipeWire) ====================
  services.pulseaudio.enable = false;
  security.rtkit.enable = true;

  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
  };

  # ==================== NIX-LD ====================
  # Permite rodar binários dinâmicos genéricos de Linux (ex.: RadioManager
  # de CPS de rádio, instaladores .run) que esperam um ld-linux.so e libs
  # em /lib, coisa que o NixOS não tem fora da Nix store.
  programs.nix-ld = {
    enable = true;
    libraries = with pkgs; [
      stdenv.cc.cc.lib # libstdc++
      zlib
      libusb1 # acesso USB direto (CPS de rádio, programadores)
      udev
      icu # runtime .NET (RadioManager e outros CPS baseados em .NET)
      fontconfig # SkiaSharp (UI gráfica do RadioManager) precisa pra achar fontes
      freetype
      harfbuzz
      # X11 — Avalonia (RadioManager) chama XInitThreads na inicialização
      libx11
      libxcursor
      libxrandr
      libxi
      libxext
      libice # sessão X11 (Avalonia chama IceAddConnectionWatch)
      libsm # gerenciamento de sessão, sempre junto do libICE
    ];
  };

  # ==================== BLUETOOTH ====================
  # Voltado ao estado mínimo original — customizações extras (disable_ertm,
  # Policy.AutoEnable/ReconnectAttempts, regra de udev de autosuspend) já
  # foram testadas e descartadas: nenhuma resolveu, e o mesmo hardware
  # pareia sem problema no Fedora com bluez "de fábrica".
  hardware.bluetooth = {
    enable = true;
    powerOnBoot = true;
    settings = {
      General = {
        Experimental = true;
        FastConnectable = true;
      };
    };
  };

  services.blueman.enable = true;

  # ==================== FONTS ====================
  # Movido de system/profiles/base.nix.
  fonts = {
    enableDefaultPackages = true;
    packages = with pkgs; [
      fira-code
      nerd-fonts.fira-mono
      nerd-fonts.fira-code
      nerd-fonts.droid-sans-mono
      nerd-fonts.jetbrains-mono
      libertine
      noto-fonts-color-emoji
      nerd-fonts.symbols-only
    ];

    fontconfig = {
      enable = true;
      defaultFonts = {
        monospace = ["JetBrainsMono Nerd Font"];
      };
    };
  };
}
