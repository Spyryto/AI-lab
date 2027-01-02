import runner.Node.Fs;
import shared.Protocol.Request;
import shared.Protocol.RequestKind;

// Adattatori DOM, Firefox e porta derivati da SidebarInboxTest della baseline.
class VerifyReceiveReason {
    static function main() {
        run(function(ok, label) {
            if (!ok) throw label;
        });
    }

    public static function run(check:(Bool, String)->Void):Void {
        // Il DOM simulato crea qualunque id a richiesta. Verifica anche i file reali.
        var html = Fs.readFileSync("extension/sidebar.html", "utf8");
        var css = Fs.readFileSync("extension/sidebar.css", "utf8");
        check(html.split('id="receiveTask"').length == 2 &&
            ~/<button [^>]*id="receiveTask"[^>]*aria-describedby="receiveReason"[^>]*>/.match(html),
            "associazione Ricevi");
        check(html.split('id="receiveReason"').length == 2 &&
            ~/<div [^>]*id="receiveReason"[^>]*role="status"[^>]*>/.match(html), "stato accessibile");
        for (level in ["idle", "active", "warn"])
            check(css.indexOf(':root [data-level="$level"] { color:') >= 0, "colore " + level);

        var fields = new Map<String, Dynamic>();
        function field(id:String):Dynamic {
            if (!fields.exists(id)) {
                var listeners:Array<Dynamic> = [];
                fields.set(id, {
                    value:"", checked:false, textContent:"",
                    appendChild:function(_) {},
                    disabled:false,
                    setAttribute:function(name:String, value:String) {
                        if (name == "data-level") field(id).level = value;
                    },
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
        var retry:Void->Void = null;
        var consent = true;
        var window = {
            location:{hash:""},
            confirm:function(message:String) {
                if (message.indexOf("Scartare") >= 0) return consent;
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
            setTimeout:function(callback, delay:Int) {
                if (delay == 15000) {
                    check(retry == null, "un solo tentativo programmato");
                    retry = callback;
                    return 2;
                }
                timeout = callback;
                return 3;
            },
            clearTimeout:function(id:Int) {
                if (id == 2) retry = null;
            }
        };
        var messages:Array<Request> = [];
        var reply:Dynamic->Void = null;
        var disconnect:Dynamic->Void = null;
        var load:Dynamic->Void = null;
        var port = {
            onMessage:{addListener:function(callback) reply = callback},
            onDisconnect:{addListener:function(callback) disconnect = callback},
            postMessage:function(request:Request) messages.push(request)
        };
        function resolved(value:Dynamic):Dynamic {
            return {then:function(callback:Dynamic, _) callback(value)};
        }
        var tab = {id:7, url:"https://chatgpt.com/c/original", title:"Test"};
        var outcome = "busy";
        var attempts = 0;
        var browser = {
            runtime:{connectNative:function(_) return port},
            tabs:{
                query:function(options:Dynamic) return resolved(options.url == null ? [] : [tab]),
                get:function(_) return resolved(tab),
                sendMessage:function(id:Int, message:Dynamic) {
                    check(id == 7 && message.url == tab.url, "sola conversazione autorizzata");
                    attempts++;
                    return resolved({status:outcome, reason:"diagnostica"});
                }
            },
            storage:{local:{
                get:function(key:String):Dynamic {
                    if (key == "profiles") return {then:function(callback, _) load = callback};
                    return resolved({});
                },
                set:function(_) return js.lib.Promise.resolve(true)
            }}
        };
        var context = {window:window, browser:browser, setInterval:function(_, _) return 0};
        var source = Fs.readFileSync("build/sidebar.js", "utf8");
        js.Syntax.code("require('node:vm').runInNewContext({0}, {1})", source, context);

        function state(locked:Bool, ?task:Dynamic) {
            reply({kind:"state", locked:locked, canCancel:task != null, task:task, message:""});
        }
        var answered = 0;
        function receive(id:String, alreadyStarted:Bool = false) {
            var last = messages[messages.length - 1];
            check(last.kind == RequestKind.Receive && last.requestId > answered, "richiesta di ricezione");
            answered = last.requestId;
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

        // Testi e livelli fissati da Main della review, indipendenti dai tre run.
        var disconnected = "Ricezione disconnessa.";
        var fake = "Ricezione disponibile solo con Codex reale.";
        var profiles = "Ricezione in attesa dei profili.";
        var directory = "Ricezione in attesa della directory.";
        var reading = "Lettura inbox…";
        var runner = "Ricezione in attesa del runner.";
        var checks = "Ricezione in attesa delle verifiche.";
        var json = "Ricezione manuale bloccata dal JSON.";

        function observe(label:String, expected:String, level:String = "warn", blocked:Bool = true) {
            var button = field("receiveTask");
            var reason = field("receiveReason");
            var status = field("autoStartStatus");
            var before = messages.length;
            // Aggira il disabled del browser per esercitare anche la guardia nel gestore.
            if (blocked || button.disabled) button.onclick(null);
            var snapshot = {
                label:label,
                disabled:button.disabled,
                receiveReason:[reason.textContent, reason.level],
                autoStartStatus:[status.textContent, status.level],
                requests:messages.slice(before)
            };
            js.Syntax.code("console.log({0})", haxe.Json.stringify(snapshot));
            check(button.disabled == blocked, label + " disponibilità");
            check(status.textContent == expected && status.level == level, label + " autoStartStatus");
            check(reason.textContent == (blocked ? expected : ""), label + " testo");
            check(reason.level == (blocked ? level : "idle"), label + " data-level");
            check(messages.length == before, label + " richieste");
        }
        function edit(id:String, value:String) {
            var element = field(id);
            element.value = value;
            if (element.oninput != null) element.oninput(null);
            else element.edit();
        }
        function selectProfile(name:String) {
            field("profile").value = name;
            field("profile").onchange(null);
        }
        observe("disconnected-fake", disconnected, "idle");
        state(false);
        observe("fake-loading", fake, "idle");
        // Simula un cambio programmatico mentre la lettura locale è sospesa.
        selectProfile("local");
        observe("storage-directory", profiles);
        load({});
        check(messages[messages.length - 1].kind == RequestKind.LoadProfiles, "richiesta profili su disco");
        observe("disk-directory", profiles);
        edit("directory", "repo");
        observe("disk", profiles);
        reply({kind:"profiles", message:"", profiles:{items:[], selected:"local"}});
        observe("directory", directory);
        edit("directory", "   ");
        observe("spaces", directory);
        edit("taskJson", "{}");
        observe("spaces-json", directory);
        edit("directory", "repo");
        observe("json", json);
        field("refreshBranches").onclick(null);
        check(messages[messages.length - 1].kind == RequestKind.Branches, "richiesta rami");
        var branchId = messages[messages.length - 1].requestId;
        observe("branches-json", checks);
        state(true);
        observe("lock-branches-json", runner);
        state(false);
        edit("taskJson", "");
        observe("branches", checks);
        reply({kind:"branches", requestId:branchId, message:"", branches:[]});
        field("verify").onclick(null);
        check(messages[messages.length - 1].kind == RequestKind.Diagnose, "richiesta diagnostica");
        var diagnosticId = messages[messages.length - 1].requestId;
        observe("diagnostics", checks);
        edit("taskJson", "{}");
        observe("diagnostics-json", checks);
        reply({kind:"diagnostics", requestId:diagnosticId, locked:false, canCancel:false, message:""});
        edit("taskJson", "");
        state(true);
        observe("lock", runner);
        reply({kind:"state", locked:false, canCancel:true, message:""});
        observe("cancel-without-lock", runner);
        state(false);
        field("receiveTask").onclick(null);
        observe("manual", reading, "active");
        state(true);
        observe("pending-lock", reading, "active");
        timeout();
        observe("timeout-lock", "Ricezione in ritardo.");
        state(false);
        observe("timeout", "Ricezione in ritardo.");
        edit("directory", "");
        observe("directory-timeout", directory);
        receive("late");
        edit("directory", "repo");
        enable();
        edit("taskJson", "{}");
        tick();
        observe("poll-json", reading, "active");
        receive("protected");
        edit("taskJson", "");
        field("receiveTask").onclick(null);
        receive("A");
        field("start").onclick(null);
        observe("start-pending", runner);
        var task:Dynamic = {id:"first", status:"running", config:messages[messages.length - 1].config,
            result:"", durationMs:0, detail:""};
        state(true, task);
        reply({kind:"state", locked:false, canCancel:false, task:task, message:""});
        observe("running-without-lock", runner);
        state(false);
        field("autoReceive").checked = false;
        field("autoReceive").onchange(null);
        observe("timer-off", "Attiva la ricezione per l’avvio automatico.", "idle", false);
        enable();
        observe("ready", "Ricezione automatica attiva.", "active", false);
        task.status = "unknown";
        reply({kind:"state", locked:false, canCancel:false, task:task, message:""});
        observe("unknown", "Avvio automatico in attesa di verifica.", "warn", false);
        state(false);
        arm();
        observe("initial", "Verifica dell’incarico iniziale…", "active");
        receive("existing");
        field("chatChoice").value = "0";
        field("chatBind").onclick(null);
        field("chatAuto").checked = true;
        field("chatAuto").onchange(null);
        tick();
        receive("fresh");
        var submitted = Reflect.copy(messages[messages.length - 2].config);
        submitted.prompt = "fresh";
        submitted.assignmentId = "fresh";
        task.config = submitted;
        task.id = "newRun";
        task.status = "running";
        state(true, task);
        task.status = "succeeded";
        reply({kind:"state", locked:false, canCancel:false, task:task, message:""});
        check(attempts == 1 && retry != null, "notifica pendente");
        observe("chat-pending", "Ricezione automatica in pausa per la notifica.", "warn", false);
        field("chatDismiss").onclick(null);
        edit("model", "edited");
        observe("model-draft", "Avvio automatico bloccato dai campi modificati.", "warn", false);
        edit("prompt", "draft");
        observe("model-prompt-draft", "Avvio automatico bloccato dai campi modificati.", "warn", false);
        field("receiveTask").onclick(null);
        receive("replacement");
        selectProfile("fake");
        observe("fake", fake, "idle");
        selectProfile("local");
        edit("directory", "repo");
        disconnect(port);
        observe("disconnected", disconnected, "idle");
    }
}
