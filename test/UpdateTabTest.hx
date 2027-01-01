import js.lib.Promise;
import runner.Node.Fs;
import shared.Protocol.Request;
import shared.Protocol.RequestKind;

class UpdateTabTest {
    public static function run(check:(Bool, String)->Void):Void {
        var fields = new Map<String, Dynamic>();
        function field(id:String):Dynamic {
            if (!fields.exists(id)) fields.set(id, {hidden:true, setAttribute:function(_, _) {}});
            return fields.get(id);
        }
        var document = {
            body:{appendChild:function(_) {}},
            getElementById:field,
            createElement:function(_) return {appendChild:function(_) {}},
            addEventListener:function(_, callback:Dynamic) callback(null)
        };
        var authorize:Dynamic->Void = null;
        var reply:Dynamic->Void = null;
        var lost:Dynamic->Void = null;
        var sidebarLost:Dynamic->Void = null;
        var requests:Array<Request> = [];
        var otherOpen = true;
        var closed = false;
        var browser = {
            runtime:{
                connect:function(_) return {
                    onMessage:{addListener:function(callback) authorize = callback},
                    onDisconnect:{addListener:function(callback) sidebarLost = callback},
                    disconnect:function() {}
                },
                connectNative:function(_) return {
                    onMessage:{addListener:function(callback) reply = callback},
                    onDisconnect:{addListener:function(callback) lost = callback},
                    postMessage:function(request) requests.push(request),
                    disconnect:function() {}
                }
            },
            tabs:{
                getCurrent:function() return Promise.resolve({id:42}),
                onDetached:{addListener:function(_) {}}
            },
            windows:{
                getCurrent:function() return Promise.resolve({id:1}),
                getAll:function() return Promise.resolve([{id:1}, {id:2}])
            },
            sidebarAction:{
                isOpen:function(window:Dynamic) return Promise.resolve(window.windowId == 1 ? !closed : otherOpen),
                close:function() {
                    closed = true;
                    sidebarLost(null);
                    return Promise.resolve(null);
                }
            }
        };
        var source = Fs.readFileSync("build/sidebar.js", "utf8");
        function open() {
            var context = {window:{location:{hash:"#update-test"}, document:document}, browser:browser};
            js.Syntax.code("require('node:vm').runInNewContext({0}, {1})", source, context);
        }
        // Drain the simulated Firefox promise callbacks before each user gesture.
        function nextTurn():Promise<Bool> {
            return new Promise(function(resolve, _) js.Syntax.code("setImmediate({0}, true)", resolve));
        }
        var offer = {current:"0.1.13", available:"0.1.14", target:"test"};
        open();
        check(requests.length == 0, "una scheda ripristinata non autorizza il download");
        authorize(offer);
        check(requests.length == 1 && requests[0].kind == PrepareUpdate, "porta indipendente per la preparazione");
        reply({phase:"ready"});
        var install:Dynamic = field("installUpdate");
        var status:Dynamic = field("updateStatus");
        nextTurn().then(function(_) {
            check(install.hidden && !field("retryWindows").hidden && !closed, "seconda sidebar blocca l’installazione");
            otherOpen = false;
            field("retryWindows").onclick(null);
            return nextTurn();
        }).then(function(_) {
            check(!install.hidden, "conferma dopo verifica finestre");
            install.onclick(null);
            check(closed && requests.length == 1, "chiusura nel gesto prima della richiesta nativa");
            return nextTurn();
        }).then(function(_) {
            check(requests.length == 2 && requests[1].kind == InstallUpdate &&
                status.textContent.indexOf("in corso") >= 0, "attesa dell’esito nativo dopo chiusura sidebar");
            reply({phase:"installed", message:"Ricarica in about:debugging"});
            lost(null);
            check(status.textContent.indexOf("Ricarica") >= 0, "esito reale conservato dopo il distacco");
            open();
            authorize(offer);
            lost(null);
            reply({phase:"ready"});
            check(install.hidden && status.textContent.indexOf("non confermato") >= 0 && requests.length == 3,
                "disconnessione anticipata blocca anche le risposte tardive");
        });
    }
}
