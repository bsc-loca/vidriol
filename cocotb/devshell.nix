{
  # standard nix utilities
  callPackage,
  lib,
  mkShell,

  # uv2nix
  uv2nix,
  pyproject-nix,
  pyproject-build-systems,
  pythonInterpreters,

  # environment packages
  verilator,
  perl,
  lz4,
  zlib,
}:
let
  workspace = uv2nix.lib.workspace.loadWorkspace {
    workspaceRoot = ./.;
  };
  overlay = workspace.mkPyprojectOverlay {
    sourcePreference = "wheel";
  };
  pythonBase = callPackage pyproject-nix.build.packages {
    python = lib.head (
      pyproject-nix.lib.util.filterPythonInterpreters {
        inherit (workspace) requires-python;
        inherit pythonInterpreters;
      }
    );
  };
  pythonSet = pythonBase.overrideScope (
    lib.composeManyExtensions [
      pyproject-build-systems.overlays.wheel
      overlay
    ]
  );
  venv = pythonSet.mkVirtualEnv "instruction_cache_dos-cocotb-env" workspace.deps.default;
in
mkShell {
  packages = [
    verilator
    venv
    perl
    lz4
    zlib
  ];
  env = {
    UV_NO_SYNC = "1";
    UV_PYTHON = pythonSet.python.interpreter;
    UV_PYTHON_DOWNLOADS = "never";
    CCACHE_SLOPPINESS = "random_seed";
  };
  shellHook = ''
    unset PYTHONPATH
    export REPO_ROOT=$(git rev-parse --show-toplevel)
    export NIX_HARDENING_ENABLE=""
  '';
}
