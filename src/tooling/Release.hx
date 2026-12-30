package tooling;

import haxe.io.Bytes;
import js.lib.Promise;
import js.Syntax;
import runner.Node.Buffer;

class Release {
    static final latestUrl = "https://api.github.com/repos/Spyryto/AI-lab/releases/latest";
    public final version:String;
    public final filename:String;
    final archiveUrl:String;

    static function components(version:String):Array<String> {
        if (!Std.isOfType(version, String) || !~/^(0|[1-9][0-9]*)(\.(0|[1-9][0-9]*)){2}$/.match(version))
            throw "Versione stabile non valida.";
        return version.split(".");
    }

    public static function newer(candidate:String, installed:String):Bool {
        var next = components(candidate);
        var current = components(installed);
        for (i in 0...3) {
            // Compare decimal digits without integer truncation or floating-point rounding.
            if (next[i].length != current[i].length) return next[i].length > current[i].length;
            if (next[i] != current[i]) return next[i] > current[i];
        }
        return false;
    }

    public function new(metadata:Dynamic) {
        var tag:String = metadata.tag_name;
        if (!Syntax.strictEq(metadata.draft, false) || !Syntax.strictEq(metadata.prerelease, false) ||
            !Std.isOfType(tag, String) || !StringTools.startsWith(tag, "v"))
            throw "Release non stabile.";
        version = tag.substr(1);
        components(version);
        filename = 'ai-lab-windows-$version.zip';
        archiveUrl = 'https://github.com/Spyryto/AI-lab/releases/download/$tag/$filename';
        var assets:Array<Dynamic> = metadata.assets;
        if (!Std.isOfType(assets, Array)) throw "Allegati mancanti.";
        for (suffix in ["", ".sha256"]) {
            var matches = assets.filter(asset -> Syntax.strictEq(asset.name, filename + suffix));
            if (matches.length != 1 || !Syntax.strictEq(matches[0].browser_download_url, archiveUrl + suffix))
                throw "Allegato ufficiale mancante o ambiguo: " + filename + suffix;
        }
    }

    public static function latest():Promise<Release> {
        return download(latestUrl, 1024 * 1024).then(data -> new Release(haxe.Json.parse(data.toString())));
    }

    public function fetchPackage():Promise<VerifiedPackage> {
        return download(archiveUrl + ".sha256", 512).then(checksum ->
            download(archiveUrl, 16 * 1024 * 1024).then(data ->
                new VerifiedPackage(this, data, checksum.toString())));
    }

    // Only the canonical GitHub URL may redirect to the release asset CDN.
    static function download(url:String, limit:Int):Promise<Bytes> {
        var signal:Dynamic = Syntax.code("AbortSignal.timeout(30000)");
        function request(address:String):Promise<Dynamic> {
            var options = {redirect:"manual", signal:signal, headers:{"User-Agent":"AI-lab-updater"}};
            return Syntax.code("fetch({0}, {1})", address, options);
        }
        return request(url).then(function(response:Dynamic):Promise<Dynamic> {
            if (url != latestUrl && response.status == 302) {
                var location:String = response.headers.get("location");
                if (location != null && StringTools.startsWith(location, "https://release-assets.githubusercontent.com/"))
                    return request(location);
            }
            return Promise.resolve(response);
        }).then(function(response:Dynamic):Promise<Bytes> {
            if (response.status != 200) throw "GitHub HTTP " + response.status;
            var reader = response.body.getReader();
            var chunks:Array<Buffer> = [];
            var size = 0;
            function read():Promise<Bytes> {
                var part:Promise<Dynamic> = reader.read();
                return part.then(function(chunk:Dynamic):Promise<Bytes> {
                    if (chunk.done) return Promise.resolve(Bytes.ofHex(Buffer.concat(chunks).toString("hex")));
                    size += chunk.value.length;
                    if (size > limit) {
                        reader.cancel();
                        throw "Download troppo grande.";
                    }
                    chunks.push(chunk.value);
                    return read();
                });
            }
            return read();
        });
    }
}
