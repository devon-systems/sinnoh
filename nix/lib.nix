{
  lib,
  self,
  ...
}: {
  flake.lib = {
    # Hash a single repository file into the Nix store so unrelated repo edits
    # do not invalidate host derivations.
    repoFile = path:
      builtins.path {
        path = self + "/${path}";
        name = baseNameOf path;
      };

    # Native S3 repository URI on Backblaze B2 (avoids rclone runtime wrapper).
    b2BackupRepository = path: "s3:https://s3.us-east-005.backblazeb2.com/aly-backups/${path}";

    # Re-wrap the cached restic binary without rclone in PATH.
    resticWithoutRclone = pkgs:
      pkgs.runCommand "restic-no-rclone-${pkgs.restic.version}" {
        nativeBuildInputs = [pkgs.makeBinaryWrapper];
        inherit (pkgs.restic) meta;
      } ''
        mkdir -p $out/bin
        cp ${pkgs.restic}/bin/.restic-wrapped $out/bin/.restic-wrapped
        makeBinaryWrapper $out/bin/.restic-wrapped $out/bin/restic \
          --prefix PATH : ${lib.makeBinPath [pkgs.openssh]} \
          --suffix PATH : ${lib.makeBinPath [pkgs.fuse3]}
      '';

    # Output paths for CI build planning in a single pure evaluation.
    ciTargets = {
      nixos = lib.mapAttrs (_: cfg: cfg.config.system.build.toplevel.outPath) (self.nixosConfigurations or {});
      devshell = {
        devshell = self.devShells.x86_64-linux.default.outPath;
      };
    };
  };
}
