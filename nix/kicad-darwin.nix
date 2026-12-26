{ stdenvNoCC, fetchurl, undmg, makeWrapper, version }:

# Nixpkgs marks the source build broken on Darwin. Keep upstream's signed
# application, Python framework, pcbnew extension and stock libraries together.
stdenvNoCC.mkDerivation {
  pname = "kicad-bin";
  inherit version;
  src = fetchurl {
    url = "https://github.com/KiCad/kicad-source-mirror/releases/download/${version}/kicad-unified-universal-${version}.dmg";
    hash = "sha256-703NQnjEbT780oyNsnPVlX1o79oCj2v3m0gR/FMC3Gg=";
  };

  nativeBuildInputs = [ undmg makeWrapper ];
  sourceRoot = ".";
  dontFixup = true;
  installPhase = ''
    runHook preInstall
    mkdir -p "$out/Applications" "$out/bin"
    mv "$(find . -name KiCad.app -prune -print -quit)" "$out/Applications/KiCad.app"
    app="$out/Applications/KiCad.app/Contents"
    for tool in kicad kicad-cli; do
      makeWrapper "$app/MacOS/$tool" "$out/bin/$tool"
    done
    test -x "$app/Frameworks/Python.framework/Versions/Current/bin/python3"
    test -d "$app/SharedSupport/footprints"
    runHook postInstall
  '';
  meta.platforms = [ "aarch64-darwin" ];
}
