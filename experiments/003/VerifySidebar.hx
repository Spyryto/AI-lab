import runner.Node.Fs;
import shared.Protocol.Request;
import shared.Protocol.RequestKind;

// Adattatori DOM, Firefox e porta derivati da SidebarInboxTest della baseline.
class VerifySidebar {
    static function main() {
        run(function(ok, label) {
            if (!ok) throw label;
        });
    }

    public static function run(check:(Bool, String)->Void):Void {
        // Run the packaged sidebar code with a synchronous Firefox fixture and a manual clock.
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
        var port = {
            onMessage:{addListener:function(callback) reply = callback},
            onDisconnect:{addListener:function(_) {}},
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

        var cursor = 0;
        function observe(label:String) {
            var controls = ["start", "receiveTask", "autoReceive", "autoStart"];
            var snapshot = {
                label:label,
                enabled:[for (id in controls) !field(id).disabled],
                checked:[field("autoReceive").checked, field("autoStart").checked],
                feedback:[for (id in ["startReason", "autoStartStatus", "inboxStatus"])
                    [field(id).textContent, field(id).level]],
                values:[for (id in ["prompt", "model", "taskJson"]) field(id).value],
                unlock:!field("unlockPanel").hidden,
                attempts:attempts,
                requests:messages.slice(cursor)
            };
            js.Syntax.code("console.log({0})", haxe.Json.stringify(snapshot));
            cursor = messages.length;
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
        state(false);
        reply({kind:"profiles", message:""});
        selectProfile("fake");
        edit("prompt", "manual");
        observe("fake");
        selectProfile("local");
        edit("directory", "");
        edit("prompt", "");
        edit("taskJson", "{}");
        observe("directory-json-emptyPrompt");
        edit("taskJson", "");
        observe("directory");
        edit("directory", "repo");
        observe("emptyPrompt");
        enable();
        field("receiveTask").onclick(null);
        observe("manualReceive");
        receive("A");
        observe("imported");
        field("start").onclick(null);
        state(true, {id:"first", status:"running", config:messages[messages.length - 1].config,
            result:"", durationMs:0, detail:""});
        state(false);
        observe("idle");
        state(true);
        tick();
        observe("lock");
        edit("taskJson", "{}");
        observe("lock-json");
        state(false);
        observe("json");
        tick();
        observe("json-poll");
        receive("B");
        observe("json-protected");
        edit("taskJson", "");
        var task:Dynamic = {id:"run", status:"unknown", config:messages[messages.length - 1].config,
            result:"", durationMs:0, detail:""};
        function refresh() {
            reply({kind:"state", locked:false, canCancel:false, task:task, message:""});
        }
        refresh();
        observe("unknown");
        field("acknowledge").onclick(null);
        task.inactiveConfirmedFor = "other";
        refresh();
        observe("wrongId");
        task.inactiveConfirmedFor = task.id;
        refresh();
        observe("confirmed");
        state(false);
        tick();
        tick();
        observe("pending");
        timeout();
        tick();
        observe("timeout");
        receive("late");
        observe("late");
        arm();
        receive("initial");
        check(field("autoStart").checked, "armato");
        observe("armed");
        task.inactiveConfirmedFor = null;
        refresh();
        observe("revoked");
        state(false);
        arm();
        receive("existing");
        field("chatChoice").value = "0";
        field("chatBind").onclick(null);
        field("chatAuto").checked = true;
        field("chatAuto").onchange(null);
        tick();
        receive("fresh");
        observe("automatic");
        var submitted = Reflect.copy(messages[messages.length - 2].config);
        submitted.prompt = "fresh";
        submitted.assignmentId = "fresh";
        task.config = submitted;
        task.id = "newRun";
        task.status = "running";
        state(true, task);
        task.status = "succeeded";
        refresh();
        tick();
        // Invocazione diretta per distinguere il controllo nel gestore dal disabled.
        field("start").onclick(null);
        check(attempts == 1 && retry != null, "notifica pendente");
        observe("chat-pending");
        field("chatDismiss").onclick(null);
        edit("model", "edited");
        observe("model-draft");
        tick();
        receive("replace");
        observe("model-protected");
        field("autoStart").checked = false;
        field("autoStart").onchange(null);
        observe("draft-disarmed");
        edit("prompt", "draft");
        tick();
        receive("another");
        observe("prompt-protected");
        field("start").onclick(null);
        observe("manualStart");
    }
}

