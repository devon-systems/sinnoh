_: {
  flake.nixosModules.systemd = {
    systemd = {
      coredump.enable = false;
      enableEmergencyMode = false;
    };

    system.forbiddenDependenciesRegexes = [
      "chromium"
      "electron"
      "firefox"
      "gtk4"
      "gtk\\+3"
      "mesa"
      "qtbase"
      "rustc"
      "texlive"
      "wayland"
      "webkitgtk"
    ];
  };
}
