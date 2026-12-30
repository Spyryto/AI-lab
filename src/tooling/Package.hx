package tooling;

import haxe.io.Bytes;
import haxe.io.BytesOutput;
import haxe.zip.Writer;
import runner.Node.Buffer;
import runner.Node.Fs;
import runner.Node.Path;
import runner.Node.Process;

class Package {
    static function main():Void {
        var version = Payload.version(".");
        var name = "ai-lab-windows-" + version;
        assemble("build", name);
        var output:String = Reflect.field(Process.env, "GITHUB_OUTPUT");
        if (output != null) Fs.appendFileSync(output, "artifact_name=" + name + "\nversion=" + version + "\n");
        Process.stdout.write("Pacchetto in build/package, ZIP e SHA-256 in build/release/" + name + ".zip{,.sha256}\n");
    }

    public static function assemble(root:String, name:String):Void {
        var destination = Path.join(root, "package");
        Fs.rmSync(destination, {recursive:true, force:true});
        Payload.copy(destination, file -> switch file {
            case "extension/sidebar.js": "build/sidebar.js";
            case "extension/page-probe.js": "build/page-probe.js";
            case "diagnostics/fake-codex.js": "build/fake-codex.js";
            case "runner.js": "build/runner.js";
            default: file;
        });

        // Keep release assets outside the directory zipped by upload-artifact.
        var release = Path.join(root, "release");
        Fs.mkdirSync(release, {recursive:true});
        var filename = name + ".zip";
        var archive = Path.join(release, filename);
        var bytes = encode(file -> Bytes.ofHex(Fs.readFileSync(Path.join(destination, file), "hex")));
        Fs.writeFileSync(archive, Buffer.from(bytes.toHex(), "hex"));
        var digest = haxe.crypto.Sha256.make(bytes).toHex();
        Fs.writeFileSync(archive + ".sha256", digest + "  " + filename + "\n");
    }

    public static function encode(read:String->Bytes):Bytes {
        var output = new BytesOutput();
        var writer = new Writer(output);
        for (file in Payload.files) {
            var data = read(file);
            // Stable timestamps and forward slashes keep entries independent of the build host.
            writer.writeEntryHeader({
                fileName:file, fileTime:new Date(2000, 0, 1, 0, 0, 0),
                compressed:false, data:data, dataSize:data.length, fileSize:data.length, crc32:null
            });
            output.write(data);
        }
        writer.writeCDR();
        return output.getBytes();
    }
}
