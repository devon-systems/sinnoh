_: {
  flake.nixosModules.shellTools = {pkgs, ...}: {
    environment.systemPackages = with pkgs; [
      duf
      dust
      jq
      tmux
    ];
  };
}
