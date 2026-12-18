_: {
  flake.nixosModules.shellTools = {
    config,
    lib,
    pkgs,
    ...
  }: {
    users.users.aly.packages = with pkgs; [
      age
      duf
      dust
      (lib.mkIf config.programs.htop.enable config.programs.htop.package)
      just
      tmux
    ];
  };
}
