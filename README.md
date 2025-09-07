# Search engine randomizer

## Example flake.nix

```nix
{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    search-randomizer = {
      url = "github:AntoninHorkel/search-randomizer";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };
  outputs =
    { search-randomizer, ... }:
    {
      # TODO
    };
}
```
