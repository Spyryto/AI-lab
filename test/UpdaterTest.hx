import haxe.io.Bytes;
import js.lib.Promise;
import runner.Install;
import runner.InstallPath;
import runner.Node.Buffer;
import runner.Node.Fs;
import runner.Node.Path;
import runner.TaskStore;
import runner.UpdateSession;
import shared.Protocol.RequestKind;
import shared.Protocol.Response;
import tooling.Package;
import tooling.Payload;
import tooling.Release;
import tooling.VerifiedPackage;

class UpdaterTest {
    static function fails(action:Void->Void):Bool {
        try {
            action();
            return false;
        } catch (_:Dynamic) {
            return true;
        }
    }

    public static function run(root:String, check:(Bool, String)->Void):Void {
        check(Release.newer("0.1.10", "0.1.9") && Release.newer("1.0.0", "0.99.99")
            && !Release.newer("0.1.11", "0.1.11") && !Release.newer("0.9.9", "0.10.0"), "ordine numerico release");
        for (invalid in ["0.1.11-rc", "0.01.11", "0.1", "0.1.11/extra"])
            check(fails(() -> Release.newer(invalid, "0.1.9")), "versione non valida " + invalid);

        var version = Payload.version(".");
        var filename = 'ai-lab-windows-$version.zip';
        var base = 'https://github.com/Spyryto/AI-lab/releases/download/v$version/';
        function metadata() {
            return {tag_name:"v" + version, draft:false, prerelease:false, assets:[
                for (suffix in ["", ".sha256"]) {name:filename + suffix, browser_download_url:base + filename + suffix}
            ]};
        }
        var invalid = metadata();
        invalid.draft = true;
        check(fails(() -> new Release(invalid)), "bozza respinta");
        invalid = metadata();
        invalid.prerelease = true;
        check(fails(() -> new Release(invalid)), "prerelease respinta");
        invalid = metadata();
        invalid.assets.pop();
        check(fails(() -> new Release(invalid)), "checksum assente");
        invalid = metadata();
        invalid.assets.push(invalid.assets[0]);
        check(fails(() -> new Release(invalid)), "ZIP duplicato");
        invalid = metadata();
        invalid.assets[0].name = "ai-lab-windows.zip";
        check(fails(() -> new Release(invalid)), "ZIP senza versione");
        invalid = metadata();
        invalid.assets[1].browser_download_url = "https://example.org/" + filename + ".sha256";
        check(fails(() -> new Release(invalid)), "origine checksum non ufficiale");

        var release = new Release(metadata());
        var path = Path.join(root, "release", filename);
        var bytes = Bytes.ofHex(Fs.readFileSync(path, "hex"));
        var checksum = Fs.readFileSync(path + ".sha256", "utf8");
        var payload = new VerifiedPackage(release, bytes, checksum);
        check(fails(() -> new VerifiedPackage(release, bytes, checksum.substr(1))), "digest errato");
        check(fails(() -> new VerifiedPackage(release, bytes, checksum + checksum)), "checksum ambiguo");
        check(fails(() -> new VerifiedPackage(release, bytes, StringTools.replace(checksum, filename, "other.zip"))),
            "checksum riferito ad altro ZIP");

        function reject(data:Bytes, reason:String) {
            var hash = haxe.crypto.Sha256.make(data).toHex() + "  " + filename + "\n";
            check(fails(() -> new VerifiedPackage(release, data, hash)), reason);
        }
        for (name in ["../evil.bat", "..\\evil.bat", "unknown.bat"]) {
            var data = bytes.sub(0, bytes.length);
            data.blit(30, Bytes.ofString(name), 0, name.length);
            reject(data, "percorso respinto " + name);
        }
        var damaged = bytes.sub(0, bytes.length);
        var central = bytes.getInt32(bytes.length - 6);
        damaged.set(central + 38, 1);
        reject(damaged, "attributi directory centrale");
        reject(bytes.sub(0, bytes.length - 1), "ZIP troncato");
        var source = Path.join(root, "package");
        var manifestPath = Path.join(source, "extension", "manifest.json");
        var old = haxe.Json.parse(Fs.readFileSync(manifestPath, "utf8"));
        old.version = "0.1.12";
        check(Release.newer(version, old.version), "aggiornamento dalla 0.1.12 alla versione del pacchetto");
        reject(Package.encode(file -> file == "extension/manifest.json" ? Bytes.ofString(haxe.Json.stringify(old))
            : Bytes.ofHex(Fs.readFileSync(Path.join(source, file), "hex"))), "manifest diverso dal tag");

        var store = new TaskStore(Path.join(root, "update user"));
        var manifest = Install.update(source, store, _ -> {});
        Fs.writeFileSync(manifest, haxe.Json.stringify(old));
        var log = Path.join(store.root, "history.log");
        Fs.writeFileSync(log, "preserved");
        var profiles = Path.join(store.root, "profiles.json");
        new runner.ProfileStore(store.root).write({
            selected:"saved-123",
            items:[{id:"saved-123", name:"Collaudo", config:{
                directory:root, prompt:"", codexPath:"codex", model:"fake-model",
                cloud:false, environment:"", branch:"mvp/update-test"
            }}]
        });
        var originalProfiles = Fs.readFileSync(profiles, "utf8");
        var standard = Path.join(store.root, "install");
        check(!Fs.existsSync(InstallPath.settings(store)), "0.1.12 senza configurazione");
        Install.applyRelease(payload, store, old.version, standard, _ -> {});
        check(Payload.version(standard) == version, "upgrade nella destinazione storica");
        Fs.writeFileSync(manifest, haxe.Json.stringify(old));

        var custom = Path.join(root, "Program Files", "AI lab");
        var legacyBatch = Path.join(standard, "update.bat");
        function reject(_:String):Void throw "registry";
        check(fails(() -> Install.update(source, store, reject, null, custom))
            && InstallPath.selected(store) == standard && Fs.existsSync(legacyBatch)
            && !Fs.existsSync(custom), "cambio fallito ripristina il launcher precedente");
        var registered = "";
        var customManifest = Install.update(source, store, path -> registered = path, null, custom);
        var host = haxe.Json.parse(Fs.readFileSync(registered, "utf8"));
        check(customManifest == Path.join(custom, "extension", "manifest.json")
            && registered == Path.join(custom, "native-host.json") && host.path == Path.join(custom, "native-host.cmd")
            && Fs.readFileSync(host.path, "utf8").indexOf(Path.join(custom, "runner.js")) >= 0,
            "manifest e launcher nella destinazione personalizzata");
        check(Payload.version(standard) == old.version && Fs.existsSync(legacyBatch + ".disabled")
            && !Fs.existsSync(legacyBatch), "copia precedente conservata con updater 0.1.12 disabilitato");
        check(Install.update(source, new TaskStore(store.root), _ -> {}) == customManifest,
            "installazione senza argomenti riusa la scelta");
        var other = Path.join(root, "other install");
        check(fails(() -> Install.update(source, store, reject, null, other))
            && InstallPath.selected(store) == custom && !Fs.existsSync(other), "configurazione ripristinata");
        Fs.writeFileSync(customManifest, haxe.Json.stringify(old));
        check(fails(() -> runner.Updater.installed(store, standard))
            && fails(() -> Install.applyRelease(payload, store, old.version, standard, _ -> {}))
            && Payload.version(custom) == old.version, "copia obsoleta respinta anche a parità di versione");

        function apply() Install.applyRelease(payload, store, old.version, custom, _ -> {});
        check(fails(() -> Install.applyRelease(payload, store, old.version, custom, reject))
            && runner.Updater.installed(store) == old.version && !Fs.existsSync(store.installLock()), "rollback release");
        check(Fs.readFileSync(profiles, "utf8") == originalProfiles && Fs.readFileSync(log, "utf8") == "preserved",
            "profili e log conservati dopo il rollback alla 0.1.12");
        store.acquire("busy");
        check(fails(apply), "task avviato durante il download");
        store.release("busy");
        apply();
        check(runner.Updater.installed(store) == version && Fs.readFileSync(log, "utf8") == "preserved"
            && fails(apply), "release installata, log conservato e conferma obsoleta respinta");
        check(Fs.readFileSync(profiles, "utf8") == originalProfiles, "profili conservati dopo il passaggio alla nuova versione");

        check(Install.update(source, store, _ -> {}, null, standard) == manifest
            && InstallPath.selected(store) == standard && Fs.existsSync(legacyBatch)
            && Fs.existsSync(customManifest) && fails(() -> runner.Updater.installed(store, custom)),
            "ritorno alla cartella predefinita senza cancellare la copia personalizzata");

        // Exercise the real fetch/stream path with local Node Response fixtures only.
        var global:Dynamic = js.Syntax.code("globalThis");
        var original = global.fetch;
        var badDigest = false;
        var cdn = "https://release-assets.githubusercontent.com/fixture";
        global.fetch = function(url:String, options:Dynamic) {
            var response:Dynamic = switch url {
                case "https://api.github.com/repos/Spyryto/AI-lab/releases/latest":
                    js.Syntax.code("new Response({0})", haxe.Json.stringify(metadata()));
                case _ if (url == base + filename + ".sha256"): js.Syntax.code("new Response({0})", badDigest ? "bad" : checksum);
                case _ if (url == base + filename): js.Syntax.code("Response.redirect({0}, 302)", cdn);
                case _ if (url == cdn): js.Syntax.code("new Response({0})", Buffer.from(bytes.toHex(), "hex"));
                default: throw "URL inatteso " + url;
            };
            return Promise.resolve(response);
        };
        Release.latest().then(value -> value.fetchPackage()).then(function(downloaded:VerifiedPackage) {
            check(downloaded.version == version, "download simulato con redirect CDN");
            var sessionStore = new TaskStore(Path.join(root, "browser profile"));
            var directory = Path.join(root, "custom program");
            var installed = Install.update(source, sessionStore, _ -> {}, null, directory);
            Fs.writeFileSync(installed, haxe.Json.stringify(old));
            var answer:Response->Void = null;
            var session:UpdateSession = null;
            function connect() {
                session = new UpdateSession(sessionStore, directory, response -> answer(response), _ -> {});
            }
            function request(kind:RequestKind, ?offer:shared.Protocol.UpdateOffer):Promise<Response> {
                return new Promise(function(resolve, _) {
                    answer = resolve;
                    session.handle({kind:kind, offer:offer});
                });
            }
            connect();
            var proposal:shared.Protocol.UpdateOffer = null;
            return request(CheckUpdate).then(function(response) {
                proposal = response.offer;
                check(response.phase == "available" && proposal.available == version, "proposta stabile simulata");
                connect();
                badDigest = true;
                return request(PrepareUpdate, proposal);
            }).then(function(response) {
                check(response.phase == "error" && response.message.indexOf("SHA-256") >= 0, "checksum blocca la scheda");
                badDigest = false;
                return request(PrepareUpdate, proposal);
            }).then(function(response) {
                check(response.phase == "ready" && Payload.version(directory) == old.version, "preparazione senza installazione");
                session.close();
                connect();
                return request(InstallUpdate);
            }).then(function(response) {
                check(response.phase == "error", "porta chiusa invalida il pacchetto");
                return request(PrepareUpdate, proposal);
            }).then(function(response) {
                check(response.phase == "ready", "nuova preparazione");
                sessionStore.acquire("other-task");
                return request(InstallUpdate);
            }).then(function(response) {
                check(response.phase == "error" && sessionStore.locked(), "task concorrente preservato");
                sessionStore.release("other-task");
                return request(PrepareUpdate, proposal);
            }).then(function(response) {
                check(response.phase == "ready", "pacchetto pronto per destinazione originale");
                Fs.writeFileSync(InstallPath.settings(sessionStore), haxe.Json.stringify(standard));
                return request(InstallUpdate);
            }).then(function(response) {
                check(response.phase == "error" && Payload.version(directory) == old.version, "cambio destinazione blocca la conferma");
                Fs.writeFileSync(InstallPath.settings(sessionStore), haxe.Json.stringify(directory));
                return request(PrepareUpdate, proposal);
            }).then(function(response) {
                check(response.phase == "ready", "preparazione nella cartella personalizzata");
                return request(InstallUpdate);
            }).then(function(response) {
                check(response.phase == "installed" && Payload.version(directory) == version, "esito dopo installazione reale in fixture");
                return request(InstallUpdate);
            }).then(function(response) {
                check(response.phase == "error", "conferma già consumata");
                return request(CheckUpdate);
            }).then(function(response) {
                check(response.phase == "current", "nessun upgrade alla stessa versione");
            });
        }).then(function(_) {
            global.fetch = (_, _) -> Promise.resolve(js.Syntax.code("new Response(null, {status: 403})"));
            return Release.latest();
        }).then(function(_) {
            check(false, "errore HTTP ignorato");
        }, function(error:Dynamic) {
            global.fetch = original;
            check(Std.string(error).indexOf("HTTP 403") >= 0, "errore HTTP propagato");
        });
    }
}
