package runner;

import runner.Node.Fs;
import runner.Node.Process;
import runner.Node.Path;
import shared.Protocol.Request;
import shared.Protocol.RequestKind;
import shared.Protocol.Response;
import shared.Protocol.UpdateOffer;
import tooling.Release;
import tooling.VerifiedPackage;

// A verified archive belongs only to the native port that downloaded it.
// Nothing on disk can be picked up by a later tab or a restarted host.
class UpdateSession {
    final store:TaskStore;
    final origin:String;
    final send:Response->Void;
    final registerHost:Null<String->Void>;
    var busy = false;
    var closed = false;
    var offer:Null<UpdateOffer>;
    var prepared:Null<VerifiedPackage>;
    var expires:Float;

    public function new(store:TaskStore, origin:String, send:Response->Void, ?registerHost:String->Void) {
        this.store = store;
        this.origin = origin;
        this.send = send;
        this.registerHost = registerHost;
    }

    public function close():Void {
        closed = true;
        prepared = null;
    }

    function report(phase:String, message:String):Void {
        busy = false;
        if (!closed) send({kind:"update", phase:phase, message:message, offer:offer,
            task:null, locked:false, canCancel:false});
    }

    function fail(error:Dynamic):Void {
        prepared = null;
        offer = null;
        report("error", Std.string(error));
    }

    function validate():Void {
        if (closed || offer == null || !Std.isOfType(offer.current, String) ||
            !Std.isOfType(offer.target, String) || Updater.installed(store, origin) != offer.current ||
            Updater.identity(origin) != offer.target || !Release.newer(offer.available, offer.current))
            throw "Installazione cambiata o proposta non valida. Ripeti il controllo.";
        if (Fs.existsSync(store.installLock())) throw "Installazione già in corso o lock presente.";
        store.requireIdleForInstall();
    }

    public function handle(request:Request):Void {
        if (closed) return;
        try {
            if (busy || (prepared != null && request.kind != InstallUpdate)) {
                fail("Richieste concorrenti. Ripeti il controllo.");
                close();
                return;
            }
            busy = true;
            switch request.kind {
                case CheckUpdate:
                    prepared = null;
                    var current = Updater.installed(store, origin);
                    var target = Updater.identity(origin);
                    Release.latest().then(function(release) {
                        offer = {current:current, target:target, available:release.version};
                        report(Release.newer(release.version, current) ? "available" : "current",
                            Updater.information(current, release));
                    }).catchError(fail);
                case PrepareUpdate:
                    if (Process.platform != "win32" && registerHost == null) throw "Aggiornamento solo su Windows.";
                    // A previous updater may have generated a launcher that still
                    // pins the program directory in cmd.exe. Never try to move it.
                    if (Path.relative(origin, Process.cwd()) == "")
                        throw "Launcher precedente nella cartella attiva. Usa update.bat con le sidebar chiuse.";
                    offer = request.offer;
                    validate();
                    Release.latest().then(function(release) {
                        validate();
                        if (release.version != offer.available) throw "Release cambiata. Ripeti il controllo.";
                        return release.fetchPackage();
                    }).then(function(payload:VerifiedPackage) {
                        validate();
                        prepared = payload;
                        expires = haxe.Timer.stamp() + 600;
                        report("ready", "Pacchetto verificato (SHA-256).");
                    }).catchError(fail);
                case InstallUpdate:
                    var payload = prepared;
                    prepared = null;
                    if (payload == null || haxe.Timer.stamp() >= expires)
                        throw "Preparazione assente o scaduta.";
                    validate();
                    Install.applyRelease(payload, store, offer.current, origin, registerHost, offer.target);
                    report("installed", 'Installata ${payload.version}. Scegli Ricarica in about:debugging e riapri la sidebar.');
                default: throw "Richiesta di aggiornamento non valida.";
            }
        } catch (error:Dynamic) {
            fail(error);
        }
    }
}
