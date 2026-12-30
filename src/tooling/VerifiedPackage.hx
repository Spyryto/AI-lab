package tooling;

import haxe.io.Bytes;
import js.Syntax;
import runner.Node.Buffer;
import runner.Node.Fs;
import runner.Node.Path;

class VerifiedPackage {
    final files = new Map<String, Bytes>();
    public final version:String;

    public function new(release:Release, archive:Bytes, checksum:String) {
        version = release.version;
        var digest = haxe.crypto.Sha256.make(archive).toHex();
        if (StringTools.replace(checksum, "\r\n", "\n") != digest + "  " + release.filename + "\n")
            throw "Checksum SHA-256 o nome ZIP errato.";

        // Package writes uncompressed files in a fixed order. Never allocate from an
        // unchecked ZIP length or use an archive-supplied path on the filesystem.
        var offset = 0;
        for (name in Payload.files) {
            var start = offset + 30 + name.length;
            if (start > archive.length || archive.getInt32(offset) != 0x04034b50 ||
                archive.getUInt16(offset + 26) != name.length || archive.getString(offset + 30, name.length) != name)
                throw "Voce ZIP inattesa, attesa " + name;
            var size = archive.getInt32(offset + 18);
            if (size <= 0 || size > archive.length - start) throw "Dimensione ZIP non valida.";
            files.set(name, archive.sub(start, size));
            offset = start + size;
        }
        // Recreate the official format to check CRCs, flags, attributes (including
        // symlinks), central directory, offsets and absence of trailing entries.
        if (Package.encode(files.get).compare(archive) != 0) throw "Struttura ZIP non valida.";
        var manifest = haxe.Json.parse(files.get("extension/manifest.json").toString());
        if (!Syntax.strictEq(manifest.version, version) ||
            !Syntax.strictEq(manifest.browser_specific_settings.gecko.id, runner.Install.extensionId) ||
            !Syntax.strictEq(manifest.manifest_version, 2) || !Syntax.strictEq(manifest.name, "AI-lab") ||
            !Syntax.strictEq(manifest.sidebar_action.default_panel, "sidebar.html") ||
            haxe.Json.stringify(manifest.permissions) != haxe.Json.stringify(["nativeMessaging", "storage", "https://chatgpt.com/*"]))
            throw "Manifest incompatibile con la release.";
    }

    public function extract(destination:String):Void {
        for (name in Payload.files) {
            var path = Path.join(destination, name);
            Fs.mkdirSync(Path.dirname(path), {recursive:true});
            Fs.writeFileSync(path, Buffer.from(files.get(name).toHex(), "hex"));
        }
    }
}
