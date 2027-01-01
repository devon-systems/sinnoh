_: {
  flake.nixosModules.sunnyshore = {
    services.k3s = {
      role = "server";
      clusterInit = true;

      extraFlags = [
        "--node-ip=10.254.0.2"
        "--advertise-address=10.254.0.2"
        "--kube-controller-manager-arg=terminated-pod-gc-threshold=10"
      ];

      extraKubeletConfig = {
        imageGCHighThresholdPercent = 65;
        imageGCLowThresholdPercent = 50;
      };
    };
  };
}
