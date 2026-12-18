_: {
  flake.nixosModules.shellTools = {pkgs, ...}: {
    users.users.aly.packages = with pkgs; [
      age
      duf
      dust
      htop
      just
      tmux
    ];
  };
}
