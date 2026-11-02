# Cocotb based tests

You can choose to setup the environment using either `uv` or `nix`.

## Running with `uv`

With `uv` installed:

```
uv sync
uv run pytest
```

## Running with `nix`

With `nix` installed and [flakes enabled](https://wiki.nixos.org/wiki/Flakes#Setup):

```
nix develop
pytest
```

Note: If you are installing `nix` for the first time, consider installing _Determinate Nix_ instead of the standard Nix distribution for flakes support.
