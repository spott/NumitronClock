pkgs:
let
  version = "10.0.6";
  darwin = pkgs.stdenv.hostPlatform.isDarwin;
  kicad =
    if darwin then pkgs.callPackage ./kicad-darwin.nix { inherit version; }
    else
      assert pkgs.lib.assertMsg (pkgs.kicad.version == version)
        "Update the KiCad version and macOS DMG hash together with nixpkgs";
      # The board uses .step filenames. Use the original pinned model tree
      # below and keep the stock footprints from being rewritten to .stpZ.
      pkgs.kicad.override { with3d = false; compressStep = false; };
  contents = "${kicad}/Applications/KiCad.app/Contents";

  # pcbnew is a native extension. Run it with the interpreter it was built
  # against, independently of the Python used for netlist and PDF tools.
  python = if darwin then "${contents}/Frameworks/Python.framework/Versions/Current"
    else pkgs.python3.withPackages (p: [ p.kicad ] ++ kicad.pythonPath);
  kicadPython = pkgs.writeShellScriptBin "kicad-python" ''
    unset PYTHONHOME PYTHONPATH PYTHONOPTIMIZE
    export PYTHONNOUSERSITE=1
    exec "${python}/bin/python3" "$@"
  '';
  tools = [
    kicad
    kicadPython
    (pkgs.python3.withPackages (p: [ p.sexpdata p.pypdf ]))
    pkgs.poppler-utils
    pkgs.librsvg
  ];
  env = {
    KICAD_PYTHON = "${kicadPython}/bin/kicad-python";
    KICAD10_3DMODEL_DIR = if darwin then "${contents}/SharedSupport/3dmodels"
      else kicad.libraries.packages3d.src;
    KICAD10_FOOTPRINT_DIR = if darwin then "${contents}/SharedSupport/footprints"
      else "${kicad.libraries.footprints}/share/kicad/footprints";
    KICAD10_SYMBOL_DIR = if darwin then "${contents}/SharedSupport/symbols"
      else "${kicad.libraries.symbols}/share/kicad/symbols";
    KICAD10_TEMPLATE_DIR = if darwin then "${contents}/SharedSupport/template"
      else kicad.template_dir;
    FONTCONFIG_FILE = pkgs.makeFontsConf { fontDirectories = [ pkgs.liberation_ttf ]; };
  };

  # The CLI doesn't initialize the library tables on first use. Seed an
  # isolated profile so reviews work before anyone has launched the GUI.
  initKiCad = ''
    export KICAD_CONFIG_HOME="$PWD/tmp/kicad-${version}"
    mkdir -p "$KICAD_CONFIG_HOME/10.0"
    for table in fp-lib-table sym-lib-table; do
      if [ ! -e "$KICAD_CONFIG_HOME/10.0/$table" ]; then
        install -m 644 "$KICAD10_TEMPLATE_DIR/$table" "$KICAD_CONFIG_HOME/10.0/$table"
      fi
    done
  '';
in {
  shell = pkgs.mkShellNoCC (env // {
    packages = tools ++ [ pkgs.freerouting ];
    shellHook = initKiCad;
  });

  check = pkgs.runCommand "numitron-hardware" (env // {
    nativeBuildInputs = tools ++ [ pkgs.writableTmpDirAsHomeHook ];
  }) ''
    cp -R ${../hardware} hardware
    cp -R ${../scripts} scripts
    ln -s ${../datasheets} datasheets
    chmod -R u+w hardware
    mkdir docs
    ${initKiCad}
    test "$(kicad-cli version)" = "${version}"
    kicad-python - <<'PY'
    import os
    import sys
    from pathlib import Path
    sys.path.insert(0, "scripts")
    import pcbnew
    from pcb_common import load_footprint
    assert pcbnew.GetBuildVersion() == "${version}", pcbnew.GetBuildVersion()
    footprint = load_footprint("Capacitor_SMD:C_0603_1608Metric")
    model = Path(os.path.expandvars(footprint.Models()[0].m_Filename))
    assert model.suffix == ".step" and model.is_file(), model
    PY
    bash scripts/review.sh
    bash scripts/review_placement.sh
    mkdir "$out"
    cp review/*.txt "$out/"
  '';
}
