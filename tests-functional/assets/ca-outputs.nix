let
  common = {
    name = "outputs";
    system = "x86_64-linux";
    builder = "/bin/sh";
  };
  mk =
    ca:
    derivation (
      common
      // {
        outputs = [
          "out"
          "dev"
        ];
        __contentAddressed = ca;
      }
    );
  regular = mk false;
  contentAddressed = mk true;
in
{
  inherit regular contentAddressed;
  single = derivation (common // { __contentAddressed = true; });
  brokenCA = contentAddressed // {
    dev.outPath = abort "broken CA output";
  };
  broken = regular // {
    dev.outPath = abort "broken dev output";
  };
}
