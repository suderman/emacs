{
  inputs,
  pkgs,
  # Terminal-only build for headless hosts: no GUI toolkit, PDF rendering,
  # video previews, C/C++ tooling, or Pandoc.
  tty ? false,
  ...
}: let
  inherit (pkgs) lib;

  configSource = lib.fileset.toSource {
    root = ../..;
    fileset = lib.fileset.unions [
      ../../early-init.el
      ../../init.el
      (lib.fileset.fileFilter (file: file.hasExt "el") ../../lisp)
      ../../assets
    ];
  };

  configFiles =
    [../../init.el]
    ++ lib.sort builtins.lessThan
    (builtins.filter
      (file: lib.hasSuffix ".el" (toString file))
      (lib.filesystem.listFilesRecursive ../../lisp));

  emacsBase =
    (
      if tty
      then pkgs.emacs31-nox
      else pkgs.emacs31-pgtk
    ).overrideAttrs (old: {
      patches =
        (old.patches or [])
        ++ [./emacs-tty-menu-restore.patch]
        ++ lib.optionals (!tty) [
          ./emacs-pgtk-toolbar-scale.patch
          ./emacs-pgtk-svg-cache-scale.patch
        ];
    });
  # Preserve package compilation when Home Manager wraps Emacs again.
  emacsSetupHook =
    pkgs.makeSetupHook {
      name = "emacs-load-path-hook";
    }
    emacsBase.setupHook;
  epubThumbnailer = pkgs.writeShellScriptBin "epub-thumbnailer" ''
    exec ${pkgs.gnome-epub-thumbnailer}/bin/gnome-epub-thumbnailer \
      -s "$3" "$1" "$2"
  '';
  # nixpkgs' twig-language-server is a different, older implementation.
  twiggyPin = inputs.pins.default.npm.twiggy-language-server;
  twiggyLanguageServer = pkgs.stdenvNoCC.mkDerivation {
    inherit (twiggyPin) pname version;
    src = pkgs.fetchurl {inherit (twiggyPin) url hash;};
    nativeBuildInputs = [pkgs.makeWrapper];
    installPhase = ''
      mkdir -p $out/lib/twiggy-language-server $out/bin
      cp -r . $out/lib/twiggy-language-server
      makeWrapper ${lib.getExe pkgs.nodejs} $out/bin/twiggy-language-server \
        --add-flags $out/lib/twiggy-language-server/bin/server.js
    '';
  };

  # Parsing the config in Nix is slow, so every consumer reads
  # use-packages.json instead. `nix run .#update-use-packages` refreshes it.
  # Parse each file alone: the whole config as one string needs about 16 GB,
  # which kills the GitHub runner.
  parsedUsePackages = lib.unique (lib.concatMap (file:
    (pkgs.callPackage "${inputs.emacs-overlay}/parse.nix" {}).parsePackagesFromUsePackage {
      configText = builtins.readFile file;
      alwaysEnsure = true;
    })
  configFiles);

  emacsWithDependencies = (pkgs.emacsPackagesFor emacsBase).emacsWithPackages (epkgs:
    # A name missing from epkgs falls back to package.el, as upstream does.
      map (name: epkgs.${name} or null) (lib.importJSON ./use-packages.json)
      ++ (
        let
          kitty-graphics = epkgs.trivialBuild {
            pname = "kitty-graphics";
            version = inputs.kitty-graphics.shortRev;
            src = inputs.kitty-graphics;
            packageRequires = [];
          };
        in
          (with epkgs; [
            kitty-graphics
            jinx
            treesit-grammars.with-all-grammars
          ])
          ++ lib.optionals (!tty) (
            [epkgs.pdf-tools]
            ++ (with pkgs; [
              wl-clipboard
              # Kitty graphics inline video and video thumbnails in terminal frames.
              # Headless variants skip ffplay, yt-dlp, and their GUI stacks.
              ffmpeg-headless
              ffmpegthumbnailer
              mpv-unwrapped
              clang-tools
              pandoc
            ])
          )
          ++ (with pkgs; [
            fd
            ripgrep
            git
            rsync
            python3
            vips
            mediainfo
            epubThumbnailer
            poppler-utils
            imagemagick
            p7zip
            enchant
            hunspell
            hunspellDicts.en_US
            bash-language-server
            basedpyright
            gopls
            lua-language-server
            marksman
            nil
            phpactor
            ruby-lsp
            rust-analyzer
            taplo
            tree-sitter
            twiggyLanguageServer
            typescript-language-server
            vscode-langservers-extracted
            yaml-language-server
            alejandra
            prettier
            ruff
            shellcheck
            shfmt
            sqlfluff
            stylua
            treefmt
            yamlfmt
          ])
      ));
in
  pkgs.symlinkJoin {
    inherit (emacsWithDependencies) name;
    paths = [
      emacsWithDependencies
      emacsSetupHook
    ];
    nativeBuildInputs = [pkgs.makeWrapper];
    postBuild = ''
      wrapProgram "$out/bin/emacs" \
        --add-flags "--init-directory ${configSource}" \
        --set-default DICPATH "${pkgs.hunspellDicts.en_US}/share/hunspell"
    '';
    passthru = {inherit parsedUsePackages;};
    meta = emacsWithDependencies.meta // {mainProgram = "emacs";};
  }
