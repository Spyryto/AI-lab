import runner.Node.Fs;
import shared.Protocol.ProfileData;
import shared.Protocol.Request;
import shared.Protocol.RequestKind;

class SidebarInboxTest {
    public static function run(check:(Bool, String)->Void):Void {
        runSidebar(check);
        runSidebar(check, true);
        runSidebar(check, true, true);
    }

    static function runSidebar(check:(Bool, String)->Void, withBackup:Bool = false, withArchive:Bool = false):Void {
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
        var retry:Void->Void = null;
        function retryNow() {
            var callback = retry;
            retry = null;
            callback();
        }
        var consent = false;
        var profileName:Null<String> = null;
        var window = {
            location:{hash:""},
            prompt:function(_, initial:String) {
                check(initial == "Firefox", "nome del profilo da modificare");
                return profileName;
            },
            confirm:function(message:String) {
                if (message.indexOf("Eliminare") >= 0) return consent;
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
        var writes:Array<String> = [];
        var backup:ProfileData = {
            selected:"saved-7",
            items:[{id:"saved-7", name:"Firefox", config:{
                directory:"repo", prompt:"", codexPath:"cli", model:"old", cloud:true,
                environment:"env", branch:"topic", skipGitRepoCheck:true
            }}]
        };
        var reply:Dynamic->Void = null;
        var port = {
            onMessage:{addListener:function(callback) reply = callback},
            onDisconnect:{addListener:function(_) {}},
            postMessage:function(request:Request) {
                if (request.kind == SaveProfiles) writes.push("native");
                messages.push(request);
            }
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
                get:function(key:String) return resolved(withBackup && key == "profiles" ? {profiles:backup} : {}),
                set:function(value:Dynamic) {
                    if (value.profiles != null) {
                        writes.push("firefox");
                        backup = value.profiles;
                    }
                    return js.lib.Promise.resolve(true);
                }
            }}
        };
        var context = {window:window, browser:browser, setInterval:function(_, _) return 0};
        var source = Fs.readFileSync("build/sidebar.js", "utf8");
        var vm = js.Syntax.code("require('node:vm')");
        vm.createContext(context);
        // Firefox returns arrays in the sidebar's realm, where Haxe checks instanceof Array.
        if (withBackup) backup = vm.runInContext("(" + haxe.Json.stringify(backup) + ")", context);
        vm.runInContext(source, context);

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
        if (withBackup) {
            check(writes.length == 0 && field("profile").value == "saved-7" &&
                field("branch").value == "topic" && field("skipGitRepoCheck").checked &&
                field("prompt").value == "", "ripristino Firefox prima della risposta nativa");
            function lastSave():ProfileData {
                var request = messages[messages.length - 1];
                check(request.kind == SaveProfiles && haxe.Json.stringify(request.profiles) == haxe.Json.stringify(backup),
                    "stessi dati in Firefox e nel salvataggio nativo");
                return request.profiles;
            }
            if (withArchive) {
                reply({kind:"profiles", message:"", profiles:{items:[], selected:"local"}});
                check(field("profile").value == "local" && field("branch").value == "" &&
                    lastSave().items.length == 0 && backup.selected == "local" &&
                    writes.join(",") == "firefox,firefox,native", "archivio nativo prioritario e ordine delle scritture");
                return;
            }
            reply({kind:"profiles", message:""});
            check(lastSave().selected == "saved-7" && backup.items[0].config.branch == "topic" &&
                writes.join(",") == "firefox,native", "migrazione iniziale da Firefox");
            field("saveProfile").onclick(null);
            field("deleteProfile").onclick(null);
            check(writes.length == 2 && field("profile").value == "saved-7", "annullamento senza scritture");
            enable();
            field("prompt").value = "bozza";
            field("model").value = "new";
            profileName = "  Modificato ";
            field("saveProfile").onclick(null);
            var edited = lastSave();
            check(edited.selected == "saved-7" && edited.items.length == 1 && edited.items[0].id == "saved-7" &&
                edited.items[0].name == "Modificato" && edited.items[0].config.model == "new" &&
                edited.items[0].config.prompt == "" && field("prompt").value == "bozza" &&
                tick == null && !field("autoReceive").checked, "modifica senza prompt e reset ricezione");
            consent = true;
            field("prompt").value = "";
            field("deleteProfile").onclick(null);
            check(lastSave().selected == "fake" && backup.items.length == 0 && field("profile").value == "fake" &&
                field("prompt").value == "Prova" && field("branch").value == "" && !field("skipGitRepoCheck").checked &&
                field("deleteProfile").hidden && field("realSettings").hidden, "eliminazione e reset su Fake");
            return;
        }
        reply({kind:"profiles", message:""});
        field("checkUpdate").onclick(null);
        check(messages[messages.length - 1].kind == CheckUpdate && field("prepareUpdate").hidden,
            "controllo senza download");
        reply({kind:"update", phase:"current", message:"nessuna"});
        check(field("prepareUpdate").hidden, "nessun download a versione invariata");
        var count = messages.length;
        reply({kind:"update", phase:"available", offer:{current:"0.1.13", available:"0.1.14"}});
        check(!field("prepareUpdate").hidden && messages.length == count, "download richiede autorizzazione");
        state(true);
        field("prepareUpdate").onclick(null);
        check(field("updateStatus").textContent.indexOf("termina") >= 0, "task attivo blocca la preparazione");
        state(false);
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
        function bind() {
            field("chatChoice").value = "0";
            field("chatBind").onclick(null);
            field("chatAuto").checked = true;
            field("chatAuto").onchange(null);
        }
        function finish(id:String) {
            var task = {id:id, status:"running", config:start.config, result:"", durationMs:0, detail:""};
            state(true, task);
            task.status = "succeeded";
            for (_ in 0...2) reply({kind:"state", locked:false, canCancel:false, task:task, message:""});
        }
        bind();
        finish("third");
        before = messages.length;
        tick();
        field("start").onclick(null);
        check(messages.length == before && field("start").disabled && field("chatAuto").checked &&
            field("autoReceive").checked && field("autoStart").checked && attempts == 1, "attesa senza perdita o nuovo avvio");
        outcome = "userDraft";
        retryNow();
        check(retry != null && attempts == 2, "bozza preesistente mantiene la notifica");
        outcome = "clicked";
        retryNow();
        tick();
        receive("next");
        check(retry == null && attempts == 3 && messages[messages.length - 1].kind == RequestKind.StartAutomatic,
            "chat libera, singolo invio e ripresa automatica");
        outcome = "uncertain";
        finish("fourth");
        field("chatSend").onclick(null);
        tick();
        check(retry == null && attempts == 4 && field("chatSend").disabled &&
            field("chatStatus").textContent.indexOf("diagnostica") >= 0, "esito ambiguo senza duplicati");
        consent = false;
        field("chatDismiss").onclick(null);
        check(field("start").disabled, "archiviazione richiede conferma");
        consent = true;
        field("chatDismiss").onclick(null);
        tick();
        receive("change");
        outcome = "busy";
        finish("fifth");
        tab.url = "https://chatgpt.com/c/other";
        retryNow();
        check(attempts == 5 && retry == null && !field("chatAuto").checked && field("chatSend").disabled,
            "cambio URL revoca il collegamento");
        tab.url = "https://chatgpt.com/c/original";
        bind();
        check(retry != null, "riattivazione esplicita");
        field("chatSuspend").onclick(null);
        check(retry == null && !field("autoStart").checked && !field("chatAuto").checked && field("start").disabled,
            "sospensione mantiene la notifica e annulla il timer");
        field("chatDismiss").onclick(null);
        arm();
        receive("new-baseline");
        tick();
        field("chatSuspend").onclick(null);
        receive("suspended");
        check(!field("autoStart").checked && field("prompt").value == "change", "sospensione durante la ricezione");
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
