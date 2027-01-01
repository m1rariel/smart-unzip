import pathlib, subprocess, tempfile, zipfile, stat, os
app = "build/SmartUnzip.app/Contents/MacOS/SmartUnzip"
with tempfile.TemporaryDirectory() as tmp:
    root = pathlib.Path(tmp)
    def run(name, good=False):
        p = subprocess.run([app, "--extract", root/name], capture_output=True, text=True)
        assert p.returncode == (0 if good else 1), (name,p)
        assert (root/name).exists()
        assert not list(root.glob(".unzip-*"))
        return pathlib.Path(p.stdout.strip())
    with zipfile.ZipFile(root/"Архив.zip", "w", zipfile.ZIP_DEFLATED) as z:
        z.writestr("A b/текст.txt", "Привет")
        z.writestr("empty","")
    for n in ("Архив","Архив 2"):
        out = run("Архив.zip",True)
        assert out.name == n and (out/"A b/текст.txt").read_text() == "Привет"
        assert (out/"empty").stat().st_size == 0
    for name in ["../escape","/absolute",r"..\escape","A"]:
        with zipfile.ZipFile(root/"unsafe.zip","w") as z:
            z.writestr("a","one")
            z.writestr(name if name!="A" else "a/child","two")
        run("unsafe.zip")
        assert not (root/"escape").exists() and not (root/"unsafe").exists()
    with zipfile.ZipFile(root/"link.zip","w") as z:
        link=zipfile.ZipInfo("link")
        link.external_attr=(stat.S_IFLNK | 0o777)<<16
        z.writestr(link,"../escape")
    run("link.zip")
    (root/"broken.zip").write_bytes(b"not a zip")
    run("broken.zip")
    with zipfile.ZipFile(root/"crc.zip","w") as z:
        z.writestr("a.txt","gooddata")
    p=root/"crc.zip"
    p.write_bytes(p.read_bytes().replace(b"gooddata",b"faildata"))
    run("crc.zip")
    print("ZIP checks passed")
