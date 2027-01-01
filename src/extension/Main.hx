package extension;

import haxe.Json;
import js.Browser;
import js.html.ButtonElement;
import js.html.Element;
import js.html.InputElement;
import js.html.SelectElement;
import js.html.TextAreaElement;
import extension.Firefox.FirefoxRuntime;
import extension.Firefox.FirefoxStorage;
import extension.Firefox.FirefoxTabs;
import extension.Firefox.NativePort;
import shared.Protocol.Profile;
import shared.Protocol.RemoteBranch;
import shared.Protocol.Request;
import shared.Protocol.RequestKind;
import shared.Protocol.Response;
import shared.Protocol.TaskConfig;
import shared.Protocol.TaskStatus;
import shared.Protocol.TaskSafety;

class Main {
    static var offer:Null<shared.Protocol.UpdateOffer>;
    static var updating = false;
    static var port:Null<NativePort>;
    static var connected = false;
    static var current:Null<Response>;
    static var profiles = Profiles.defaults();
    static var saved:Array<Profile> = [];
    static var selected = "fake";
    static var diagnosticId = 0;
    static var diagnosing = false;
    static var pendingDiagnosticId = 0;
    static var profilesReady = false;
    static var diskProfilesRequested = false;
    static var diskProfilesLoading = false;
    static var diskProfilesReady = false;
    static var branchesLoading = false;
    static var branchRequestId = 0;
    static var inboxRequestId = 0;
    static var pendingConfig:Null<String>;
    static var inboxTimer:Null<Int>;
    static var automaticRequest = false;
    static var autoStart = false;
    static var armedOrigin:Null<String>;
    static var assignmentOrigin:Null<String>;
    static var discardReply = false;
    static var inboxTimedOut = false;
    static final receivedIds = new Map<String, Bool>();
    static var draft = false;
    static var submittedConfig:Null<String>;
    static var assignmentId:Null<String>;
    static var startPending = false;
    static var previousTaskId:Null<String>;
    static var chat:ChatLink;

    static function main():Void {
        Browser.document.addEventListener("DOMContentLoaded", function(_) {
            if (Browser.window.location.hash.indexOf("#update-") == 0) {
                new UpdateTab(Browser.window.location.hash.substr(1));
                return;
            }
            button("connect").onclick = function(_) connect();
            button("start").onclick = function(_) start();
            button("refresh").onclick = function(_) send({kind:RequestKind.Status});
            button("checkUpdate").onclick = function(_) {
                offer = null;
                button("prepareUpdate").hidden = true;
                text("updateVersions", "");
                button("checkUpdate").disabled = port != null;
                feedback("updateStatus", port == null ? "Connetti il runner." : "Verifica in corso…",
                    port == null ? "warn" : "active");
                send({kind:RequestKind.CheckUpdate});
            };
            button("prepareUpdate").onclick = function(_) prepareUpdate();
            button("verify").onclick = function(_) diagnose();
            button("chatTune").onclick = function(_) checkPage(true);
            button("saveProfile").onclick = function(_) saveProfile();
            button("refreshBranches").onclick = function(_) refreshBranches();
            button("receiveTask").onclick = function(_) requestAssignment();
            input("autoReceive").onchange = function(_) setAutoReceive(input("autoReceive").checked);
            input("autoStart").onchange = function(_) changeAutoStart();
            branchSelect().onchange = function(_) {
                draft = true;
                settingsChanged();
            };
            input("model").addEventListener("input", function(_) draft = true);
            for (id in ["codexPath", "cloud", "environment", "skipGitRepoCheck"]) {
                element(id).addEventListener("input", function(_) disarm());
            }
            input("directory").addEventListener("input", function(_) {
                resetInbox();
                setAssignmentId(null);
                resetBranches("");
            });
            button("deleteProfile").onclick = function(_) deleteProfile();
            button("importTask").onclick = function(_) importTask();
            button("copyResult").onclick = function(_) copyResult();
            area("taskJson").oninput = function(_) controls();
            select().onchange = function(_) applyProfile(select().value);
            button("cancel").onclick = function(_) {
                disarm();
                if (Browser.window.confirm("Interrompere il processo Codex locale? Il task Cloud potrebbe continuare.")) send({kind:RequestKind.Cancel});
            };
            button("acknowledge").onclick = function(_) {
                if (Browser.window.confirm("Confermi che il task precedente non è più attivo? Questo libera il blocco, ma non termina Codex.")) {
                    send({kind:RequestKind.Acknowledge, taskId:current.task.id});
                }
            };
            for (id in ["directory", "codexPath", "model", "cloud", "environment", "skipGitRepoCheck"]) {
                element(id).addEventListener("input", function(_) settingsChanged());
            }
            area("prompt").oninput = function(_) {
                draft = true;
                setAssignmentId(null);
                controls();
            };
            chat = new ChatLink();
            chat.onSuspend = disarm;
            chat.onChange = controls;
            loadProfiles();
            connect();
            checkPage();
        });
    }

    static function loadProfiles():Void {
        rebuildProfiles();
        applyProfile("fake");
        FirefoxStorage.get("profiles").then(function(value) {
            var data:Dynamic = Reflect.field(value, "profiles");
            if (data != null && Std.isOfType(Reflect.field(data, "items"), Array)) {
                saved = Reflect.field(data, "items");
                rebuildProfiles();
                var previous:String = Reflect.field(data, "selected");
                if (findProfile(previous) != null) applyProfile(previous);
            }
            profilesReady = true;
            requestDiskProfiles();
            controls();
            return null;
        }, function(_) {
            profilesReady = true;
            requestDiskProfiles();
            controls();
            return null;
        });
    }

    static function requestDiskProfiles():Void {
        if (!connected || !profilesReady || diskProfilesRequested) return;
        diskProfilesRequested = true;
        diskProfilesLoading = true;
        text("profileStatus", "Caricamento profili…");
        send({kind:RequestKind.LoadProfiles});
        controls();
        haxe.Timer.delay(function() {
            if (diskProfilesLoading) {
                diskProfilesLoading = false;
                text("profileStatus", "Archivio profili locale non raggiungibile; usato il backup Firefox.");
                controls();
            }
        }, 10000);
    }

    static function receiveProfiles(response:Response):Void {
        if (!diskProfilesLoading) return;
        diskProfilesLoading = false;
        if (response.message != "") {
            text("profileStatus", response.message);
            controls();
            return;
        }
        if (response.profiles != null) {
            saved = response.profiles.items;
            rebuildProfiles();
            applyProfile(response.profiles.selected);
        }
        // On first use, migrate the existing Firefox backup to the stable native archive.
        diskProfilesReady = true;
        persistProfiles();
        controls();
    }

    static function rebuildProfiles():Void {
        profiles = Profiles.defaults().concat(saved);
        select().textContent = "";
        for (profile in profiles) {
            var option = Browser.document.createOptionElement();
            option.value = profile.id;
            option.textContent = profile.name;
            select().appendChild(option);
        }
    }

    static function findProfile(id:String):Null<Profile> {
        for (profile in profiles) if (profile.id == id) return profile;
        return null;
    }

    static function applyProfile(id:String):Void {
        setAssignmentId(null);
        var profile = findProfile(id);
        if (profile == null) return;
        var previousProfile = findProfile(selected);
        if (previousProfile != null && previousProfile.config.fake == true && profile.config.fake != true && area("prompt").value == "Prova") {
            area("prompt").value = "";
        }
        selected = id;
        select().value = id;
        var config = profile.config;
        input("directory").value = config.directory;
        input("codexPath").value = config.codexPath;
        input("model").value = config.model;
        input("cloud").checked = config.cloud;
        input("environment").value = config.environment;
        input("skipGitRepoCheck").checked = config.skipGitRepoCheck == true;
        resetBranches(config.branch == null ? "" : config.branch);
        element("realSettings").hidden = config.fake == true;
        element("fakeNote").hidden = config.fake != true;
        button("deleteProfile").hidden = !StringTools.startsWith(id, "saved-");
        button("saveProfile").hidden = config.fake == true;
        if (area("prompt").value == "" && config.fake == true) area("prompt").value = "Prova";
        resetInbox();
        draft = area("prompt").value != "";
        input("directory").placeholder = config.fake == true ? "Cartella del pacchetto (automatica)" : "C:\\projects\\Mira";
        settingsChanged();
        persistProfiles();
    }

    static function persistProfiles():Void {
        if (!profilesReady) return;
        var data = {items:saved, selected:selected};
        FirefoxStorage.set({profiles:data}).catchError(function(_) {
            text("profileStatus", "Backup Firefox non disponibile.");
            return null;
        });
        if (connected && diskProfilesReady) send({kind:RequestKind.SaveProfiles, profiles:data});
    }

    static function saveProfile():Void {
        var currentProfile = findProfile(selected);
        var custom = StringTools.startsWith(selected, "saved-");
        var name = Browser.window.prompt("Nome del profilo", custom ? currentProfile.name : "");
        if (name == null || StringTools.trim(name) == "") return;
        var config = readConfig();
        config.prompt = ""; // Profiles contain only configuration, not conversation text.
        var id = custom ? selected : "saved-" + Date.now().getTime();
        saved = saved.filter(function(profile) return profile.id != id);
        saved.push({id:id, name:StringTools.trim(name), config:config});
        rebuildProfiles();
        applyProfile(id);
    }

    static function deleteProfile():Void {
        if (!StringTools.startsWith(selected, "saved-")) return;
        if (!Browser.window.confirm("Eliminare questo profilo salvato?")) return;
        saved = saved.filter(function(profile) return profile.id != selected);
        rebuildProfiles();
        applyProfile("fake");
    }

    static function resetBranches(name:String):Void {
        branchRequestId++;
        branchesLoading = false;
        branchSelect().textContent = "";
        addBranchOption("", "Default della CLI");
        if (name != "") addBranchOption(name, name);
        branchSelect().value = name;
        text("branchStatus", "");
    }

    static function addBranchOption(name:String, label:String):Void {
        var option = Browser.document.createOptionElement();
        option.value = name;
        option.textContent = label;
        branchSelect().appendChild(option);
    }

    static function refreshBranches():Void {
        if (!connected || branchesLoading) return;
        branchesLoading = true;
        var id = ++branchRequestId;
        text("branchStatus", "Lettura rami di origin…");
        controls();
        send({kind:RequestKind.Branches, config:readConfig(), requestId:id});
        haxe.Timer.delay(function() {
            if (branchesLoading && id == branchRequestId) {
                branchesLoading = false;
                text("branchStatus", "Nessuna risposta dal runner.");
                controls();
            }
        }, 15000);
    }

    static function receiveBranches(response:Response):Void {
        if (response.requestId != branchRequestId) return;
        branchesLoading = false;
        if (response.message != "" || response.branches == null) {
            text("branchStatus", response.message);
            controls();
            return;
        }
        var previous = branchSelect().value;
        branchSelect().textContent = "";
        addBranchOption("", "Default della CLI");
        for (branch in response.branches) addBranchOption(branch.name, branch.name);
        if (previous != "" && response.branches.filter(function(branch) return branch.name == previous).length == 0)
            text("branchStatus", "Il ramo precedente non è più presente su origin.");
        else
            text("branchStatus", response.branches.length + " rami di origin.");
        branchSelect().value = previous;
        if (branchSelect().selectedIndex < 0) branchSelect().value = "";
        controls();
    }

    static function settingsChanged():Void {
        diagnosticId++;
        check("codex", "idle", "Da verificare");
        check("repository", "idle", "Da verificare");
        controls();
    }

    static function readConfig():TaskConfig {
        var profile = findProfile(selected);
        return {
            directory:input("directory").value,
            prompt:area("prompt").value,
            codexPath:input("codexPath").value,
            model:input("model").value,
            cloud:input("cloud").checked,
            environment:input("environment").value,
            fake:profile != null && profile.config.fake == true,
            skipGitRepoCheck:input("skipGitRepoCheck").checked,
            branch:input("cloud").checked ? branchSelect().value : ""
        };
    }

    static function setAssignmentId(id:Null<String>, ?origin:String):Void {
        assignmentOrigin = origin;
        assignmentId = id;
        text("assignmentId", id == null ? "" : "ID incarico: " + id);
    }

    static function resetInbox():Void {
        setAutoReceive(false);
        discardReply = true;
        text("inboxStatus", "");
    }

    static function setAutoReceive(enabled:Bool):Void {
        disarm();
        if (inboxTimer != null) Browser.window.clearInterval(inboxTimer);
        inboxTimer = null;
        input("autoReceive").checked = enabled;
        if (automaticRequest) discardReply = true;
        if (enabled) inboxTimer = Browser.window.setInterval(function() {
            if (inboxTimer != null) requestAssignment(true);
        }, 15000);
        controls();
    }

    static function disarm():Void {
        if (autoStart && automaticRequest) discardReply = true;
        autoStart = false;
        armedOrigin = null;
        input("autoStart").checked = false;
        chat.setAutoStart(false);
    }

    static function knownIdle(response:Response):Bool {
        return response != null && response.locked == false && response.canCancel == false &&
            (response.task == null || TaskSafety.inactive(response.task));
    }

    static function changeAutoStart():Void {
        if (!input("autoStart").checked || input("autoStart").disabled ||
            !Browser.window.confirm("Mi fido dell’inbox origin/runner-inbox in " + input("directory").value +
                " e autorizzo l’avvio dei nuovi incarichi Codex con consumo di token. Confermo?")) {
            disarm();
            return;
        }
        autoStart = true;
        chat.setAutoStart(true);
        requestAssignment(true);
    }

    static function requestAssignment(automatic:Bool = false):Void {
        var config = readConfig();
        if ((automatic && chat.pending) || !canReceive(config) || (!automatic && hasJsonDraft())) return;
        automaticRequest = automatic;
        discardReply = false;
        inboxTimedOut = false;
        pendingConfig = Json.stringify(config);
        var id = ++inboxRequestId;
        if (!automatic) inboxNotice("");
        controls();
        send({kind:RequestKind.Receive, config:config, requestId:id});
        Browser.window.setTimeout(function() {
            if (pendingConfig != null && id == inboxRequestId && !discardReply) {
                // A UI timeout does not cancel the native fetch. Keep the slot until reply/disconnect.
                inboxTimedOut = true;
                inboxNotice("Attendi la risposta o ricarica la sidebar.", "warn");
                controls();
            }
        }, 20000);
    }

    static function receiveAssignment(response:Response):Void {
        if (pendingConfig == null || response.requestId != inboxRequestId) return;
        var unchanged = pendingConfig == Json.stringify(readConfig());
        pendingConfig = null;
        var task = response.assignment;
        // Leave the ID unseen so the next poll can validate it again after delivery.
        if (automaticRequest && chat.pending) {
            controls();
            return;
        }
        if (autoStart && automaticRequest && !discardReply) {
            if (!runnerIdle() || !knownIdle(current) || !knownIdle(response) || inboxTimedOut ||
                response.message != "" || task == null || response.originKey == null || response.alreadyStarted == null ||
                (armedOrigin != null && armedOrigin != response.originKey)) {
                disarm();
                inboxNotice("Avvio automatico sospeso. " + (response.message != "" ? response.message :
                    inboxTimedOut ? "Runner in ritardo." : "Verifica stato, origine e incarico."), "warn");
                return;
            }
            if (armedOrigin == null || response.alreadyStarted == true) {
                // Establish the baseline even when this ID has already been imported.
                armedOrigin = response.originKey;
                receivedIds.set(assignmentKey(task.id), true);
                inboxNotice("ID escluso dall’avvio automatico: " + task.id);
                controls();
                return;
            }
        }
        if (discardReply || !runnerIdle()) {
            controls();
            return;
        }
        if (inboxTimedOut) {
            inboxNotice("Risposta tardiva ignorata. Puoi riprovare.", "warn");
        } else if (response.message != "" || task == null) {
            inboxNotice(response.message == "" ? "Incarico mancante." : response.message, "error");
        } else if (automaticRequest && receivedIds.exists(assignmentKey(task.id))) {
            inboxNotice("Nessun nuovo incarico.");
        } else if (automaticRequest && (draft || !unchanged || hasJsonDraft())) {
            if (autoStart) receivedIds.set(assignmentKey(task.id), true);
            inboxNotice("Nuovo incarico disponibile (" + task.id + "). Premi Ricevi incarico per sostituire i campi.", "warn");
        } else if (!unchanged || hasJsonDraft()) {
            inboxNotice("Campi modificati durante la ricezione. Riprova.", "warn");
        } else {
            area("prompt").value = task.prompt;
            input("model").value = task.model;
            resetBranches(task.branch);
            setAssignmentId(task.id, response.originKey);
            receivedIds.set(assignmentKey(task.id), true);
            draft = true;
            settingsChanged();
            if (automaticRequest && autoStart) {
                inboxNotice("");
                start(true);
            } else {
                inboxNotice("Incarico ricevuto. Controllalo prima di avviare.", "ok");
            }
        }
        controls();
    }

    static function inboxNotice(message:String, level:String = "idle"):Void {
        // Avoid announcing the same polling result every 15 seconds in the live region.
        feedback("inboxStatus", message, level);
    }

    static function assignmentKey(id:String):String {
        return Json.stringify([input("directory").value, id]);
    }

    static function hasJsonDraft():Bool return StringTools.trim(area("taskJson").value) != "";

    static function runnerIdle():Bool {
        return connected && current != null && !current.locked && !current.canCancel && !startPending &&
            (current.task == null || current.task.status != TaskStatus.Running);
    }

    static function canReceive(config:TaskConfig):Bool {
        return runnerIdle() && pendingConfig == null && !branchesLoading && !diagnosing &&
            profilesReady && !diskProfilesLoading && config.fake != true && StringTools.trim(config.directory) != "";
    }

    static function importTask():Void {
        try {
            var task:Dynamic = Json.parse(area("taskJson").value);
            var prompt:Dynamic = Reflect.field(task, "prompt");
            var model:Dynamic = Reflect.field(task, "model");
            var branch:Dynamic = Reflect.field(task, "branch");
            if (!Std.isOfType(prompt, String) || StringTools.trim(prompt) == "") throw "Il JSON deve contenere prompt (testo).";
            if (model != null && !Std.isOfType(model, String)) throw "model deve essere una stringa.";
            if (model != null && readConfig().fake == true) throw "Seleziona un profilo Codex reale per impostare il modello.";
            if (branch != null && (!Std.isOfType(branch, String) || !readConfig().cloud))
                throw "Il ramo richiede un profilo Cloud e una stringa branch.";
            setAssignmentId(null);
            area("prompt").value = prompt;
            draft = true;
            if (branch != null) resetBranches(branch);
            if (model != null) input("model").value = model;
            area("taskJson").value = "";
            settingsChanged();
            text("error", "Incarico importato. Controlla profilo e modello, poi Avvia.");
        } catch (error:Dynamic) {
            text("error", Std.string(error));
        }
    }

    static function connect():Void {
        if (port != null) return;
        check("runner", "active", "Connessione in corso…");
        try {
            port = FirefoxRuntime.connectNative("ai_lab_runner");
            port.onMessage.addListener(render);
            port.onDisconnect.addListener(disconnected);
            send({kind:RequestKind.Status});
        } catch (error:Dynamic) {
            port = null;
            check("runner", "error", "Host non disponibile: " + Std.string(error));
            controls();
        }
    }

    static function prepareUpdate():Void {
        if (updating || offer == null) return;
        if (!connected || startPending || !knownIdle(current) || chat.pending || chat.busy) {
            feedback("updateStatus", "Verifica il runner, termina i task e gestisci le notifiche pendenti.", "warn");
            return;
        }
        // Keep this sidebar idle until its own update tab disconnects or closes it.
        updating = true;
        resetInbox();
        chat.suspend();
        Browser.document.body.setAttribute("inert", "");
        feedback("updateStatus", "Continua nella scheda di aggiornamento. Chiudila per annullare prima di installare.", "active");
        UpdateTab.open(offer, function(message) {
            updating = false;
            Browser.document.body.removeAttribute("inert");
            offer = null;
            button("prepareUpdate").hidden = true;
            feedback("updateStatus", message, "warn");
        });
    }

    static function disconnected(previous:NativePort):Void {
        offer = null;
        button("checkUpdate").disabled = false;
        button("prepareUpdate").hidden = true;
        feedback("updateStatus", "Runner disconnesso. Riconnetti e ripeti il controllo.", "error");
        setAutoReceive(false);
        port = null;
        connected = false;
        startPending = false;
        diagnosing = false;
        diskProfilesRequested = diskProfilesLoading = diskProfilesReady = false;
        if (pendingConfig != null) inboxNotice("Ricezione interrotta.", "warn");
        pendingConfig = null;
        branchesLoading = false;
        diagnosticId++;
        check("runner", previous.error == null ? "idle" : "error", previous.error == null ? "Host disconnesso" : previous.error.message);
        check("codex", "idle", "Da verificare dopo la riconnessione");
        check("repository", "idle", "Da verificare dopo la riconnessione");
        feedback("status", "Stato non aggiornato", "idle");
        controls();
    }

    static function diagnose():Void {
        checkPage();
        if (!connected || port == null) return;
        diagnosing = true;
        var id = ++diagnosticId;
        pendingDiagnosticId = id;
        check("codex", "active", "Verifica in corso…");
        check("repository", "active", "Verifica in corso…");
        controls();
        send({kind:RequestKind.Diagnose, config:readConfig(), requestId:id});
        haxe.Timer.delay(function() {
            if (diagnosing && pendingDiagnosticId == id) {
                diagnosing = false;
                check("codex", "warn", "Nessuna risposta dal runner alla diagnostica");
                check("repository", "warn", "Verifica non conclusa");
                controls();
            }
        }, 65000);
    }

    static function checkPage(?tuning:Bool = false):Void {
        if (tuning) text("chatTuning", "Verifica…");
        var bound = chat.target;
        var label = bound == null ? "Tab attiva" : "Chat collegata";
        check("chatgpt", "active", "Verifica " + label + "…");
        var lookup = bound == null ? FirefoxTabs.query({active:true, currentWindow:true}) :
            FirefoxTabs.get(bound.tabId).then(function(tab) return [tab]);
        lookup.then(function(tabs) {
            var tab = tabs.length == 0 ? null : tabs[0];
            if (tab == null || tab.id == null || tab.url == null || !StringTools.startsWith(tab.url, "https://chatgpt.com/")) {
                check("chatgpt", "warn", "Apri una tab ChatGPT e premi Verifica");
                if (tuning) text("chatTuning", "Nessuna tab ChatGPT disponibile.");
                return null;
            }
            if (bound != null && !bound.matches(tab.id, tab.url)) {
                check("chatgpt", "warn", "Conversazione cambiata: collega nuovamente la chat");
                if (tuning) text("chatTuning", "Conversazione cambiata.");
                return null;
            }
            FirefoxTabs.sendMessage(tab.id, {kind:"ai-lab-ping", tuning:tuning}).then(function(response) {
                if (response != null && response.kind == "ai-lab-pong") {
                    if (tuning) text("chatTuning", response.tuning == null ? "Composer non rilevato." : Json.stringify(response.tuning, null, "  "));
                    var state = switch (response.state) {
                        case "idle": "inattiva";
                        case "generating": "in elaborazione";
                        case "draft": "bozza presente";
                        default: "stato non riconosciuto";
                    };
                    if (response.composerFound == true) {
                        check("chatgpt", response.state == "idle" ? "ok" : response.state == "generating" ? "active" : "warn",
                            label + " · " + response.selector + " · " + state);
                    } else {
                        check("chatgpt", "warn", label + " · campo di input non rilevato");
                    }
                } else {
                    check("chatgpt", "warn", "Tab raggiunta, risposta inattesa");
                    if (tuning) text("chatTuning", "Risposta inattesa.");
                }
                return null;
            }, function(_) {
                check("chatgpt", "warn", "Ricarica la tab ChatGPT e riprova");
                if (tuning) text("chatTuning", "Ricarica la tab ChatGPT e riprova.");
                return null;
            });
            return null;
        }, function(_) {
            check("chatgpt", "error", "Impossibile verificare la tab attiva");
            if (tuning) text("chatTuning", "Tab non raggiungibile.");
            return null;
        });
    }

    static function start(automatic:Bool = false):Void {
        if (updating || chat.pending) return;
        previousTaskId = current == null || current.task == null ? null : current.task.id;
        startPending = true;
        text("error", "");
        controls();
        var config = readConfig();
        submittedConfig = Json.stringify(config);
        if (assignmentId != null) config.assignmentId = assignmentId;
        if (automatic) send({kind:RequestKind.StartAutomatic, requestId:inboxRequestId, originKey:armedOrigin});
        else send({kind:RequestKind.Start, config:config, originKey:assignmentOrigin});
    }

    static function send(request:Request):Void {
        if (port == null) return;
        try {
            port.postMessage(request);
        } catch (error:Dynamic) {
            text("error", Std.string(error));
            disconnected(port);
        }
    }

    static function render(response:Response):Void {
        connected = true;
        if (response.kind == "update") {
            button("checkUpdate").disabled = false;
            offer = response.phase == "available" ? response.offer : null;
            button("prepareUpdate").hidden = offer == null;
            if (response.offer != null && response.phase != "error")
                text("updateVersions", 'Installata ${response.offer.current} · Ultima stabile ${response.offer.available}');
            feedback("updateStatus", offer != null ? "Aggiornamento disponibile." :
                response.phase == "current" ? "Nessun aggiornamento disponibile." : response.message,
                offer != null ? "active" :
                response.phase == "current" ? "ok" : "error");
            return;
        }
        if (response.kind == "profiles") {
            receiveProfiles(response);
            return;
        }
        if (response.kind == "profiles-saved") {
            text("profileStatus", response.message == "" ? "Profili salvati sul PC." : response.message);
            return;
        }
        if (response.kind == "receive") {
            receiveAssignment(response);
            return;
        }
        if (response.kind == "branches") {
            receiveBranches(response);
            return;
        }
        if (startPending && response.kind == "state" && response.canCancel && response.task != null && response.task.id != previousTaskId) {
            if (submittedConfig == Json.stringify(readConfig())) draft = false;
            // An unattended inbox without a linked chat needs no notification slot.
            if (!autoStart || chat.target != null) chat.track(response.task.id);
        }
        startPending = false;
        current = response;
        if (autoStart && (response.kind == "error" || (response.task != null &&
            ((response.task.status == TaskStatus.Unknown && !knownIdle(response)) ||
             [TaskStatus.Interrupted, TaskStatus.Failed].contains(response.task.status))))) disarm();
        check("runner", "ok", "Host locale connesso");
        if (response.kind == "diagnostics" && response.requestId == pendingDiagnosticId) diagnosing = false;
        if (response.kind == "diagnostics" && response.diagnostics != null && response.requestId == diagnosticId) {
            check("codex", response.diagnostics.codex.level, response.diagnostics.codex.detail);
            check("repository", response.diagnostics.repository.level, response.diagnostics.repository.detail);
        }
        if (response.kind == "error") diagnosing = false;
        text("error", response.message);
        var task = response.task;
        if (task == null) {
            feedback("status", response.locked ? "Stato sconosciuto" : "Nessun task", response.locked ? "warn" : "idle");
            for (id in ["detail", "usage", "stdout", "stderr"]) text(id, "");
            showResult("");
        } else {
            var status = switch (task.status) {
                case TaskStatus.Running: "In corso";
                case TaskStatus.Succeeded: "Completato";
                case TaskStatus.Failed: "Avvio o task non riuscito";
                case TaskStatus.Interrupted: "Interrotto";
                case TaskStatus.Unknown: knownIdle(response) ? "Esito sconosciuto · inattività confermata" : "Stato sconosciuto";
            };
            var level = switch (task.status) {
                case TaskStatus.Succeeded: "ok";
                case TaskStatus.Running: "active";
                case TaskStatus.Failed: "error";
                case TaskStatus.Interrupted, TaskStatus.Unknown: "warn";
            };
            feedback("status", status + " · " + Std.int(task.durationMs / 1000) + " s", level);
            var mode = task.config.fake == true ? "Fake Codex · offline" : task.config.cloud ? "Codex Cloud" : "Codex locale";
            if (task.config.model != "") mode += " · " + task.config.model;
            var detail = mode + "\n" + task.config.directory;
            if (task.config.branch != null && task.config.branch != "") {
                detail += "\nRamo richiesto: " + task.config.branch;
                if (task.config.branchCommit != null && task.config.branchCommit != "")
                    detail += " · " + task.config.branchCommit.substr(0, 7);
            }
            if (task.threadId != null) detail += "\nThread: " + task.threadId;
            if (task.detail != "") detail += "\n" + task.detail;
            text("detail", detail);
            var tokenLabel = task.config.fake == true ? "Token simulati" : "Token";
            var unavailable = task.usage == null || (task.config.cloud && task.config.fake != true &&
                task.usage.input_tokens == 0 && task.usage.output_tokens == 0);
            text("usage", unavailable ? "Consumo non riportato dalla CLI" :
                tokenLabel + " input: " + Std.string(task.usage.input_tokens) + " · output: " + Std.string(task.usage.output_tokens));
            chat.observe(task);
            showResult(task.result);
            text("stdout", task.stdoutTail);
            text("stderr", task.stderrTail);
        }
        requestDiskProfiles();
        controls();
    }

    static function showResult(value:String):Void {
        var result = area("result");
        if (result.value != value) {
            result.value = value;
            text("copyResultStatus", "");
        }
        button("copyResult").disabled = value == "";
        result.hidden = value == "";
    }

    static function copyResult():Void {
        var result = area("result");
        result.focus();
        result.select();
        // Keep the text selected even if the browser refuses clipboard access.
        var copied = false;
        try {
            copied = Browser.document.execCommand("copy", false, "");
        } catch (_:Dynamic) {}
        text("copyResultStatus", copied ? "Copiato negli appunti." : "Testo selezionato. Premi Ctrl+C.");
    }

    static function controls():Void {
        var running = current != null && current.canCancel;
        var unknown = current != null && !running && current.task != null &&
            current.task.status == TaskStatus.Unknown && !knownIdle(current);
        var config = readConfig();
        var reason = !connected ? "Connetti il runner locale." :
            startPending ? "Avvio in corso…" :
            !profilesReady || diskProfilesLoading ? "Caricamento profili…" :
            pendingConfig != null ? "Ricezione incarico…" :
            branchesLoading ? "Lettura rami…" :
            chat.busy ? "Invio a ChatGPT in corso…" :
            chat.pending ? "Invia o archivia la notifica prima di avviare." :
            diagnosing ? "Diagnostica in corso…" :
            unknown ? "Verifica il task precedente e sblocca il nuovo avvio." :
            !knownIdle(current) ? "Task attivo o stato non verificabile." :
            config.fake != true && StringTools.trim(config.directory) == "" ? "Indica una directory di lavoro." :
            StringTools.trim(area("taskJson").value) != "" ? "Importa l'incarico JSON o svuota il campo JSON." :
            StringTools.trim(config.prompt) == "" ? "Scrivi un incarico." : "";
        element("branchPanel").hidden = config.fake == true || !config.cloud;
        button("refreshBranches").disabled = !connected || pendingConfig != null || branchesLoading || running || diagnosing || startPending ||
            StringTools.trim(config.directory) == "";
        button("receiveTask").disabled = !canReceive(config) || hasJsonDraft();
        input("autoReceive").disabled = !connected || !profilesReady || diskProfilesLoading ||
            config.fake == true || StringTools.trim(config.directory) == "";
        input("autoStart").disabled = !autoStart && (inboxTimer == null || !canReceive(config) ||
            !knownIdle(current) || chat.pending || draft || hasJsonDraft());
        select().disabled = !profilesReady || diskProfilesLoading;
        button("saveProfile").disabled = !profilesReady || diskProfilesLoading;
        button("deleteProfile").disabled = !profilesReady || diskProfilesLoading;
        button("start").disabled = reason != "";
        var active = startPending || pendingConfig != null || branchesLoading || diagnosing || diskProfilesLoading || chat.busy;
        feedback("startReason", reason, !connected ? "idle" : active ? "active" : "warn");
        automationFeedback(config);
        button("connect").hidden = connected;
        button("verify").disabled = diagnosing || running || startPending || pendingConfig != null;
        button("refresh").disabled = !connected || diagnosing || startPending;
        button("cancel").hidden = !connected || !running;
        element("unlockPanel").hidden = !connected || !unknown;
    }

    static function automationFeedback(config:TaskConfig):Void {
        var id = "autoStartStatus";
        if (!connected) feedback(id, "Ricezione disconnessa.", "idle");
        else if (config.fake == true) feedback(id, "Ricezione disponibile solo con Codex reale.", "idle");
        else if (!profilesReady || diskProfilesLoading) feedback(id, "Ricezione in attesa dei profili.", "warn");
        else if (StringTools.trim(config.directory) == "") feedback(id, "Ricezione in attesa della directory.", "warn");
        else if (pendingConfig != null) {
            if (inboxTimedOut) feedback(id, "Ricezione in ritardo.", "warn");
            else feedback(id, autoStart && armedOrigin == null ? "Verifica dell’incarico iniziale…" : "Lettura inbox…", "active");
        } else if (!runnerIdle()) feedback(id, "Ricezione in attesa del runner.", "warn");
        else if (branchesLoading || diagnosing) feedback(id, "Ricezione in attesa delle verifiche.", "warn");
        else if (hasJsonDraft()) feedback(id, "Ricezione manuale bloccata dal JSON.", "warn");
        else if (inboxTimer == null) feedback(id, "Attiva la ricezione per l’avvio automatico.", "idle");
        else if (chat.pending) feedback(id, "Ricezione automatica in pausa per la notifica.", "warn");
        else if (!knownIdle(current)) feedback(id, "Avvio automatico in attesa di verifica.", "warn");
        else if (draft) feedback(id, "Avvio automatico bloccato dai campi modificati.", "warn");
        else if (!autoStart) feedback(id, "Ricezione automatica attiva.", "active");
        else feedback(id, "Avvio automatico attivo per i nuovi ID.", "active");
    }

    static function feedback(id:String, message:String, level:String):Void {
        if (element(id).textContent != message) text(id, message);
        element(id).setAttribute("data-level", level);
    }

    static function check(id:String, level:String, detail:String):Void {
        feedback(id + "Check", detail, level);
    }

    static function element(id:String):Element return Browser.document.getElementById(id);
    static function button(id:String):ButtonElement return cast element(id);
    static function input(id:String):InputElement return cast element(id);
    static function area(id:String):TextAreaElement return cast element(id);
    static function select():SelectElement return cast element("profile");
    static function branchSelect():SelectElement return cast element("branch");
    static function text(id:String, value:String):Void element(id).textContent = value;
}
