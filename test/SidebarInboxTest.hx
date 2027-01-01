import runner.Node.Fs;
import shared.Protocol.Request;
import shared.Protocol.RequestKind;

class SidebarInboxTest {
    public static function run(check:(Bool, String)->Void):Void {
        // Run the packaged sidebar code with a synchronous Firefox fixture and a manual clock.
        var fields = new Map<String, Dynamic>();
        function field(id:String):Dynamic {
            if (!fields.exists(id)) {
                var listeners:Array<Dynamic> = [];
                fields.set(id, {
                    value:"", checked:false, textContent:"",
                    appendChild:function(_) {},
                    setAttribute:function(_, _) {},
                    addEventListener:function(_, callback:Dynamic) listeners.push(callback),
                    edit:function() {
                        for (callback in listeners) callback(null);
                    }
                });
            }
            return fields.get(id);
        }
        var tick:Void->Void = null;
        var timeout:Void->Void = null;
        var consent = false;
        var window = {
            confirm:function(message:String) {
                if (message.indexOf("non è più attivo") >= 0) return true;
                check(message.indexOf("origin") >= 0 && message.indexOf("token") >= 0, "consenso esplicito");
                return consent;
            },
            document:{
                getElementById:field,
                createElement:function(_):Dynamic return {},
                addEventListener:function(_, callback:Dynamic) callback(null)
            },
            setInterval:function(callback, delay:Int) {
                check(delay == 15000 && tick == null, "un solo timer di 15 secondi");
                tick = callback;
                return 1;
            },
            clearInterval:function(_) tick = null,
            setTimeout:function(callback, _) timeout = callback
        };
        var messages:Array<Request> = [];
        var reply:Dynamic->Void = null;
        var port = {
            onMessage:{addListener:function(callback) reply = callback},
            onDisconnect:{addListener:function(_) {}},
            postMessage:function(request:Request) messages.push(request)
        };
        function resolved(value:Dynamic):Dynamic {
            return {then:function(callback:Dynamic, _) callback(value)};
        }
        var browser = {
            runtime:{connectNative:function(_) return port},
            tabs:{query:function(_) return resolved([])},
            storage:{local:{
                get:function(_) return resolved({}),
                set:function(_) return js.lib.Promise.resolve(true)
            }}
        };
        var context = {window:window, browser:browser, setInterval:function(_, _) return 0};
        var source = Fs.readFileSync("build/sidebar.js", "utf8");
        js.Syntax.code("require('node:vm').runInNewContext({0}, {1})", source, context);

        function state(locked:Bool, ?task:Dynamic) {
            reply({kind:"state", locked:locked, canCancel:task != null, task:task, message:""});
        }
        function receive(id:String, alreadyStarted:Bool = false) {
            var last = messages[messages.length - 1];
            check(last.kind == RequestKind.Receive, "richiesta di ricezione");
            reply({kind:"receive", requestId:last.requestId, message:"",
                originKey:"repo-key", alreadyStarted:alreadyStarted, locked:false, canCancel:false, task:null,
                assignment:{id:id, prompt:id, model:"model", branch:""}});
        }
        function enable() {
            field("autoReceive").checked = true;
            field("autoReceive").onchange(null);
        }
        function arm() {
            field("autoStart").checked = true;
            field("autoStart").onchange(null);
        }
        state(false);
        reply({kind:"profiles", message:""});
        field("profile").value = "local";
        field("profile").onchange(null);
        field("directory").value = "repo";
        field("directory").edit();
        check(tick == null && !field("autoReceive").checked, "ricezione disattivata all'apertura");
        enable();
        var before = messages.length;
        state(true);
        tick();
        check(messages.length == before, "runner bloccato");
        state(false);
        tick();
        tick();
        timeout();
        tick();
        check(messages.length == before + 1, "nessuna sovrapposizione anche dopo timeout");
        receive("late");
        check(field("prompt").value == "", "risposta tardiva ignorata");
        tick();
        receive("A");
        check(field("prompt").value == "A" && messages.length == before + 2, "importazione senza avvio");
        tick();
        receive("B");
        check(field("prompt").value == "A" && field("inboxStatus").textContent.indexOf("disponibile") >= 0,
            "incarico non avviato protetto");
        field("start").onclick(null);
        var start = messages[messages.length - 1];
        check(start.kind == RequestKind.Start && start.config.assignmentId == "A", "avvio esplicito");
        state(true, {id:"run", status:"running", config:start.config, result:"", durationMs:0, detail:""});
        var uncertain:Dynamic = {id:"run", status:"unknown", config:start.config, result:"", durationMs:0, detail:""};
        function refreshUnknown() {
            reply({kind:"state", locked:false, canCancel:false, task:uncertain, message:""});
        }
        refreshUnknown();
        check(!field("unlockPanel").hidden && field("start").disabled && field("autoStart").disabled,
            "verifica richiesta anche senza lock");
        field("acknowledge").onclick(null);
        check(messages[messages.length - 1].taskId == "run", "conferma associata al task mostrato");
        uncertain.inactiveConfirmedFor = "run";
        refreshUnknown();
        check(field("unlockPanel").hidden && !field("start").disabled && !field("autoStart").checked,
            "avvio manuale consentito senza riattivare l'automazione");
        tick();
        receive("B");
        check(field("prompt").value == "B", "nuovo ID dopo avvio confermato");
        field("start").onclick(null);
        state(true, {id:"second", status:"running", config:messages[messages.length - 1].config,
            result:"", durationMs:0, detail:""});
        state(false);
        tick();
        field("autoReceive").checked = false;
        field("autoReceive").onchange(null);
        enable();
        receive("C");
        check(field("prompt").value == "B", "disattivazione invalida la richiesta in corso");
        check(!field("autoStart").checked, "ricezione separata dall’avvio");
        arm();
        check(!field("autoStart").checked, "consenso negato");
        consent = true;
        arm();
        receive("existing");
        tick();
        receive("existing");
        tick();
        receive("manual-before-reload", true);
        check(field("prompt").value == "B", "esclusi ID iniziale e avvio persistente");
        tick();
        field("taskJson").value = "{}";
        receive("json");
        check(field("prompt").value == "B", "JSON non importato protetto");
        field("taskJson").value = "";
        tick();
        receive("new");
        var automatic = messages[messages.length - 1];
        check(automatic.kind == RequestKind.StartAutomatic && automatic.originKey == "repo-key" &&
            automatic.requestId == messages[messages.length - 2].requestId, "avvio della sola ricezione validata");
        state(true, {id:"third", status:"running", config:start.config, result:"", durationMs:0, detail:""});
        state(false);
        tick();
        field("chatSuspend").onclick(null);
        receive("suspended");
        check(!field("autoStart").checked && field("prompt").value == "new", "sospensione durante la ricezione");
        arm();
        receive("baseline");
        field("model").value = "manual";
        field("model").edit();
        tick();
        receive("C");
        check(field("model").value == "manual", "modello modificato dopo l'avvio protetto");
        field("prompt").value = "bozza";
        field("prompt").oninput(null);
        tick();
        receive("A");
        check(field("inboxStatus").textContent == "Nessun nuovo incarico.", "ID già importato");
        tick();
        receive("C");
        check(field("prompt").value == "bozza", "modifica manuale protetta");
        field("receiveTask").onclick(null);
        receive("C");
        check(field("prompt").value == "C", "sostituzione manuale");
        tick();
        field("directory").value = "other";
        field("directory").edit();
        receive("D");
        check(tick == null && !field("autoReceive").checked && field("prompt").value == "C", "cambio directory");
        enable();
        field("profile").value = "cloud";
        field("profile").onchange(null);
        check(tick == null && !field("autoReceive").checked, "cambio profilo");
    }
}
