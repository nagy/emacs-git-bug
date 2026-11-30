{
  description = "Magit status sections for the git-bug bug tracker";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-parts.url = "github:hercules-ci/flake-parts";
    treefmt-nix = {
      url = "github:numtide/treefmt-nix";
      # One nixpkgs closure, so the formatter shares the package set.
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # The house Emacs package build, ERT run, lint gate and formatter.
    common.url = "github:nagy/common";
  };

  outputs =
    inputs@{
      flake-parts,
      treefmt-nix,
      common,
      ...
    }:
    flake-parts.lib.mkFlake { inherit inputs; } {
      imports = [
        treefmt-nix.flakeModule
        common.flakeModules.treefmt
        common.flakeModules.emacs
      ];

      # The markdown grammars the suite fontifies with are ELF libraries, so
      # every output stays tied to one platform.
      systems = [ "x86_64-linux" ];

      perSystem =
        { pkgs, ... }:
        {
          # Version, description, licence, homepage and maintainers come from
          # the header of git-bug.el, and the git-bug store path from the
          # `;; NIX-EMACS-PROGRAM:' annotation above `git-bug-program'.  The
          # ERT suite runs inside the package build, and the package is also
          # `checks.git-bug', which is what `nix flake check' gates.
          nagy.emacs = {
            enable = true;
            src = ./.;
            name = "git-bug";

            # Magit is what the package extends, so it travels with the
            # package and its users.
            packageRequires = [ pkgs.emacsPackages.magit ];

            # The markdown grammars are for the suite alone: bug bodies use the
            # builtin `markdown-ts-mode' with whatever grammars the user's Emacs
            # already has.  The aggregated form is the only one a wrapped Emacs
            # can see, because an individual `tree-sitter-*' derivation keeps its
            # library in `parser/' and only the wrapper fills
            # `treesit-extra-load-path'.
            buildRequires = [
              (pkgs.emacsPackages.treesit-grammars.with-grammars (grammars: [
                grammars.tree-sitter-markdown
                grammars.tree-sitter-markdown-inline
              ]))
            ];

            # The suite drives the real binary inside throwaway repositories, so
            # it byte-compiles its own files with warnings as errors first.
            tests.byteCompile = true;

            # package-lint assumes online ELPA, so the one declared dependency
            # needs a stub entry in both package tables: installability is read
            # from `package-archive-contents' and the requirements are resolved
            # against `package-alist'.  The stub rides `package-initialize',
            # which rebuilds that state on every call.
            lint.extraEval = [
              ''
                (advice-add (quote package-initialize) :after
                  (lambda (&rest _)
                    (let ((desc (package-desc-create :name (quote magit) :version (quote (4 0 0)) :reqs nil :kind (quote single) :archive "stub" :summary "stub")))
                      (push (cons (quote magit) (list desc)) package-alist)
                      (push (cons (quote magit) (list desc)) package-archive-contents))))''
            ];

            # git builds those repositories; the binary the package calls comes
            # from the source patch, not from `PATH'.
            checkInputs = [
              pkgs.git
              pkgs.writableTmpDirAsHomeHook
            ];

            # The dev shell is what talks to the CLI by hand, so it keeps both
            # binaries.  The grammars arrive through `buildRequires'.
            devShell.extraPackages = [
              pkgs.git
              pkgs.git-bug
            ];
          };
        };
    };
}
