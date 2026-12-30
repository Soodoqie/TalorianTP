"""Run Talorian regression scenarios with the sibling ATP harness. No WoW client required."""
from pathlib import Path
import runpy
import sys

TTP = Path(__file__).resolve().parents[1]
ATP = TTP.parent / "AttuneParser"


def main():
    sys.path.insert(0, str(ATP / "tests"))
    suite = runpy.run_path(str(ATP / "tests/test_hardmode_tracks.py"))
    sources = []
    versions = {}
    for folder in (ATP, TTP):
        toc = folder / (folder.name + ".toc")
        versions[folder.name] = next(
            line.split(":", 1)[1].strip()
            for line in toc.read_text("utf-8-sig").splitlines()
            if line.startswith("## Version:")
        )
        for name in suite["read_toc_lua_files"](str(folder), toc.name):
            sources.append((name, (folder / name).read_text("utf-8-sig")))
    tests = Path(__file__).with_name("talorian_sync.lua").read_text("utf-8-sig")

    def cases():
        vm = suite["scenario_vm"](True)
        vm.globals().tocVersions = vm.table_from(versions)
        vm.execute("""
            function geterrorhandler() return error end
            function GetAddOnMetadata(addon, key)
                if key == "Version" then return tocVersions[addon] end
            end
        """)
        for name, source in sources:
            vm.execute(source, name="@" + name)
        return vm.execute(tests, name="@talorian_sync.lua")

    names = sorted(cases())
    assert names
    failed = []
    for name in names:
        try:
            cases()[name]()
        except Exception as error:
            failed.append(f"{name}: {error}")
        else:
            print("PASS", name)
    print(f"{len(names) - len(failed)}/{len(names)} scenarios passed on Lua 5.1")
    if failed:
        raise AssertionError("\n".join(failed))


if __name__ == "__main__":
    main()
