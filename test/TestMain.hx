import haxe.Json;
import runner.Node.Buffer;
import runner.Node.Child;
import runner.Node.Fs;
import runner.Node.Os;
import runner.Node.Path;
import runner.Node.Process;
import runner.Node.Subprocess;
import runner.TaskRunner;
import runner.TaskStore;
import runner.Diagnostics;
import runner.Inbox;
import runner.RemoteBranches;
import runner.ProfileStore;
import shared.Protocol.RequestKind;
import shared.Protocol.Response;
import shared.Protocol.TaskConfig;
import shared.Protocol.TaskStatus;
import shared.Protocol.TaskState;
import shared.ChatTarget;
import shared.CompletionNotice;

class TestMain {
    static var root:String;
    static var directory:String;
    static var runner:TaskRunner;
    static var fakePath:String;
    static var sawProgress:Bool;
    static var timedOut:haxe.Timer;

    static function main():Void {
        root = Fs.mkdtempSync(Path.join(Os.tmpdir(), "ai-lab-test-"));
        DistributionTest.run(root, check);
        UpdaterTest.run(root, check);
        directory = Path.join(root, "workspace with spaces");
        Fs.mkdirSync(directory, {recursive:true});
        fakePath = Path.resolve("build/fake-codex.js");
        runner = new TaskRunner(new TaskStore(Path.join(root, "state")));
        timedOut = haxe.Timer.delay(function() {
            Process.stderr.write("Timeout dei test.\n");
            if (runner.snapshot().canCancel) runner.cancel();
            Process.exit(1);
        }, 20000);
        var offline = config("diag");
        offline.fake = true;
        offline.directory = "";
        var report = Diagnostics.check(offline);
        check(report.codex.level == "ok" && report.repository.level == "ok", "diagnostica profilo Fake automatica");
        testChat();
        testProfiles();
        testBranches();
        ChatComposerTest.run(check);
        SidebarDecisionsTest.run(check);
        SidebarInboxTest.run(check);
        UpdateTabTest.run(check);
        runSuccess();
    }

    static function testChat():Void {
        var url = "https://chatgpt.com/c/abc-123";
        var target = new ChatTarget(7, url, "Test");
        check(target.matches(7, url + "?x=1#bottom"), "stessa conversazione");
        check(!target.matches(8, url), "nessun invio su un'altra tab");
        check(!target.matches(7, "https://chatgpt.com/c/other"), "nessun invio dopo navigazione");
        check(ChatTarget.conversation("https://chatgpt.com/") == null, "nuova chat senza ID non collegabile");
        check(ChatTarget.conversation("https://chatgpt.com.example.com/c/abc") == null, "host esatto");
        check(ChatTarget.conversation("https://chatgpt.com/g/g-p-test/c/abc") != null, "chat di progetto");

        var notice = new CompletionNotice();
        var task:TaskState = {
            id:"one", config:config("prompt riservato"), status:TaskStatus.Succeeded,
            startedAt:0, durationMs:1000, exitCode:0, threadId:"test-thread", usage:null,
            result:"risultato riservato", stdoutTail:"", stderrTail:"", detail:""
        };
        notice.observe(task);
        check(notice.pending == null, "nessuna notifica per task storico");
        notice.track("another");
        notice.observe(task);
        check(notice.pending == null, "nessuna notifica per task altrui");
        notice.track(task.id);
        task.status = TaskStatus.Unknown;
        notice.observe(task);
        check(notice.pending == null, "stato sconosciuto non notificato");
        task.status = TaskStatus.Succeeded;
        task.config.fake = true;
        notice.observe(task);
        check(notice.pending != null && notice.pending.indexOf("Fake Codex") >= 0, "fine test offline");
        check(notice.pending.indexOf("riservato") < 0, "notifica senza prompt o risultato");
        notice.consume();
        notice.observe(task);
        check(notice.pending == null, "nessun duplicato dopo invio");
    }

    static function testProfiles():Void {
        var path = Path.join(root, "profile-home");
        Fs.mkdirSync(path, {recursive:true});
        var custom = config("prompt non da conservare", true);
        custom.branch = "mvp/runner-firefox";
        var archive = new ProfileStore(path);
        archive.write({items:[{id:"saved-123", name:"AI-lab", config:custom}], selected:"saved-123"});
        var reopened = new ProfileStore(path).read();
        check(reopened != null && reopened.selected == "saved-123", "profilo selezionato persistente");
        check(reopened.items[0].config.directory == directory && reopened.items[0].config.codexPath == fakePath &&
            reopened.items[0].name == "AI-lab" && reopened.items[0].config.branch == custom.branch, "configurazione persistente");
        check(reopened.items[0].config.prompt == "", "prompt escluso dai profili");
    }

    static function testBranches():Void {
        var repository = Path.join(root, "branch-repo");
        var origin = Path.join(root, "branch-origin.git");
        git(directory, ["init", "--bare", origin]);
        git(directory, ["init", "-b", "main", repository]);
        Fs.writeFileSync(Path.join(repository, "test.txt"), "test");
        git(repository, ["add", "test.txt"]);
        git(repository, ["-c", "user.name=AI-lab Test", "-c", "user.email=test@example.invalid", "-c", "commit.gpgsign=false", "commit", "-m", "Init"]);
        git(repository, ["branch", "mvp/test"]);
        git(repository, ["remote", "add", "origin", origin]);
        git(repository, ["push", "origin", "--all"]);
        var task = config("Incarico", true);
        task.directory = repository;
        task.branch = "mvp/test";
        var branches = RemoteBranches.list(task);
        check(branches.length == 2 && branches[1].name == "mvp/test", "lettura rami di origin senza rete");
        var prepared = RemoteBranches.prepare(task);
        check(task.branchCommit == branches[1].commit && prepared.indexOf(branches[1].commit) >= 0 &&
            StringTools.endsWith(prepared, "Incarico"), "precondizione commit e prompt");
        check(git(repository, ["branch", "--show-current"]) == "main", "nessun cambio del ramo locale");
        task.branch = "missing";
        var rejected = false;
        try {
            RemoteBranches.prepare(task);
        } catch (_:Dynamic) {
            rejected = true;
        }
        check(rejected, "ramo assente rifiutato");
        testInbox(repository, origin);
    }

    static function testInbox(repository:String, origin:String):Void {
        var publisher = Path.join(root, "publisher");
        git(directory, ["clone", "-b", "main", origin, publisher]);
        var payload = Json.stringify({id:"lab-17", prompt:"Verifica\nè", model:"demo", branch:"mvp/test", directory:"ignored"});
        Fs.writeFileSync(Path.join(publisher, "task.json"), payload);
        git(publisher, ["add", "task.json"]);
        git(publisher, ["-c", "user.name=Test", "-c", "user.email=test@example.invalid",
            "-c", "commit.gpgsign=false", "commit", "-m", "Inbox"]);
        git(publisher, ["push", "origin", "HEAD:refs/heads/runner-inbox"]);

        var task = config("", true);
        task.directory = repository;
        var local = Path.join(repository, "task.json");
        Fs.writeFileSync(local, "indice");
        git(repository, ["add", "task.json"]);
        Fs.writeFileSync(local, "bozza");
        var head = git(repository, ["rev-parse", "HEAD"]);
        var received = Inbox.receive(task);
        check(received.id == "lab-17" && received.prompt == "Verifica\nè" &&
            received.model == "demo" && received.branch == "mvp/test", "ricezione da origin");
        check(task.directory == repository && !Reflect.hasField(received, "directory"), "solo campi autorizzati");
        var originKey = Inbox.originKey(repository);
        var archive = Path.join(root, "inbox-history");
        task.prompt = received.prompt;
        task.codexPath = Path.join(root, "missing-cli.js");
        for (automatic in [false, true]) {
            task.assignmentId = automatic ? "auto" : "manual";
            var failure = "";
            try new TaskRunner(new TaskStore(archive)).start(task, automatic, originKey)
            catch (error:Dynamic) failure = Std.string(error);
            var reopened = new TaskStore(archive);
            check(failure.indexOf("Codex non trovato") >= 0 && !reopened.locked() &&
                reopened.alreadyStarted(Inbox.originKey(publisher), task.assignmentId), "tentativo persistente tra cloni dopo errore");
            check(!reopened.alreadyStarted("other-origin", task.assignmentId), "ID distinto per origin");
            try new TaskRunner(reopened).start(task, true, originKey)
            catch (error:Dynamic) failure = Std.string(error);
            check(failure.indexOf("già avviato") >= 0 && !reopened.locked(), "duplicato automatico respinto dal runner");
        }
        check(git(repository, ["rev-parse", "HEAD"]) == head && git(repository, ["branch", "--show-current"]) == "main" &&
            git(repository, ["show", ":task.json"]) == "indice" && Fs.readFileSync(local, "utf8") == "bozza",
            "HEAD, ramo, indice e bozza invariati");
        for (invalid in ["{", "{}", StringTools.replace(payload, "mvp/test", "../bad"),
                StringTools.replace(payload, "demo", "--help")]) {
            var rejected = false;
            try Inbox.parse(invalid, true) catch (_:Dynamic) rejected = true;
            check(rejected, "incarico non valido rifiutato");
        }
        git(publisher, ["push", "origin", "--delete", "runner-inbox"]);
        var failed = false;
        try Inbox.receive(task) catch (_:Dynamic) failed = true;
        check(failed, "nessun riuso di dati obsoleti dopo un fetch fallito");
        git(publisher, ["push", "origin", "HEAD:refs/heads/runner-inbox"]);
    }

    static function git(directory:String, args:Array<String>):String {
        var result = Diagnostics.run("git", args, directory);
        if (result.status != 0) throw "Git fixture non riuscito: " + result.stderr;
        return StringTools.trim(result.stdout);
    }

    static function config(prompt:String, ?cloud:Bool = false):TaskConfig {
        return {
            directory:directory, prompt:prompt, codexPath:fakePath,
            model:"fake-model", cloud:cloud, environment:cloud ? "fake-env" : ""
        };
    }

    static function runSuccess():Void {
        sawProgress = false;
        var prompt = 'testo con "virgolette" e caratteri & | >\nseconda riga è';
        runner.onChange = function(response) {
            var task = response.task;
            if (task.status == TaskStatus.Running) {
                if (task.threadId == "fake-thread") sawProgress = true;
                return;
            }
            check(task.status == TaskStatus.Succeeded, "successo");
            check(task.result == "Risultato: " + prompt, "prompt invariato, stream JSONL e Unicode");
            check(task.usage.input_tokens == 7 && task.usage.output_tokens == 3, "token");
            check(sawProgress, "evento incrementale prima della conclusione");
            check(task.stderrTail.indexOf("diagnostic") >= 0, "stderr");
            var persisted = new TaskStore(runner.store.root).status();
            check(persisted != null && persisted.id == task.id && persisted.status == TaskStatus.Succeeded, "persistenza");
            runFailure();
        };
        runner.start(config(prompt));
        var duplicateRejected = false;
        try {
            new TaskRunner(new TaskStore(runner.store.root)).start(config("another"));
        } catch (_:Dynamic) {
            duplicateRejected = true;
        }
        check(duplicateRejected, "lock condiviso");
    }

    static function runFailure():Void {
        runner.onChange = function(response) {
            if (response.task.status == TaskStatus.Running) return;
            check(response.task.status == TaskStatus.Failed && response.task.exitCode == 3, "errore CLI");
            runUntrusted();
        };
        runner.start(config("failure"));
    }

    static function runUntrusted():Void {
        runner.onChange = function(response) {
            if (response.task.status == TaskStatus.Running) return;
            check(response.task.status == TaskStatus.Failed && !response.locked, "rifiuto Git prima dell'avvio: lock rilasciato");
            runInterrupted();
        };
        runner.start(config("untrusted", true));
    }

    static function runInterrupted():Void {
        runner.onChange = function(response) {
            if (response.task.status == TaskStatus.Running) return;
            check(response.task.status == TaskStatus.Interrupted, "interruzione");
            runUnknown();
        };
        runner.start(config("interrupt"));
        haxe.Timer.delay(function() runner.cancel(), 100);
    }

    static function runUnknown():Void {
        runner.onChange = function(response) {
            if (response.task.status == TaskStatus.Running) return;
            if (response.locked) {
                check(response.task.status == TaskStatus.Unknown, "Cloud senza evento terminale");
                runner.acknowledge(response.task.id);
            } else {
                check(response.task.status == TaskStatus.Unknown, "riconoscimento esplicito, non falso successo");
                var reopened = new TaskStore(runner.store.root);
                check(reopened.status().inactiveConfirmedFor == response.task.id, "conferma persistente");
                reopened.requireIdleForInstall();
                runNative();
            }
        };
        runner.start(config("unknown", true));
    }

    static function runNative():Void {
        // Exercise the same framed stdio used by Firefox, with a different temporary home.
        var home = Path.join(root, "native-home");
        Fs.mkdirSync(home, {recursive:true});
        var environment:Dynamic = {};
        for (field in Reflect.fields(Process.env)) Reflect.setField(environment, field, Reflect.field(Process.env, field));
        Reflect.setField(environment, "HOME", home);
        Reflect.setField(environment, "USERPROFILE", home);
        var host = Subprocess.spawn(Process.execPath, [Path.resolve("build/runner.js"), "native"], {
            cwd:directory, shell:false, windowsHide:true, stdio:["pipe", "pipe", "pipe"], env:environment
        });
        var pending = Buffer.alloc(0);
        var verified = false;
        var profilesSaved = false;
        host.stderr.setEncoding("utf8").on("data", function(message:String) Process.stderr.write(message));
        host.stdout.on("data", function(chunk:Buffer) {
            pending = Buffer.concat([pending, chunk]);
            while (pending.length >= 4) {
                var length = pending.readUInt32LE(0);
                if (pending.length < length + 4) break;
                var response:Response = Json.parse(pending.subarray(4, length + 4).toString("utf8"));
                pending = pending.subarray(length + 4);
                check(response.kind != "error", "risposta nativa senza errori");
                if (response.kind == "diagnostics") {
                    check(response.requestId == 42 && response.diagnostics.codex.level == "ok", "diagnostica via Native Messaging");
                    var inboxConfig = config("", true);
                    inboxConfig.directory = Path.join(root, "branch-repo");
                    host.stdin.write(frame({kind:RequestKind.Receive, config:inboxConfig, requestId:43}));
                } else if (response.kind == "receive") {
                    check(response.requestId == 43 && response.message == "" && response.assignment.id == "lab-17" &&
                        response.task == null && !response.locked, "ricezione via Native Messaging senza avvio");
                    host.stdin.write(frame({kind:RequestKind.StartAutomatic, originKey:response.originKey,
                        requestId:43, config:config("ignored")}));
                } else if (response.kind == "profiles") {
                    if (!profilesSaved) {
                        check(response.profiles == null && response.message == "", "archivio inizialmente vuoto");
                        host.stdin.write(frame({kind:RequestKind.SaveProfiles, profiles:{
                            items:[{id:"saved-456", name:"Native", config:config("non salvare")}], selected:"saved-456"
                        }}));
                    } else {
                        check(response.profiles.selected == "saved-456" && response.profiles.items[0].config.prompt == "",
                            "profili via Native Messaging");
                        var offline = config("diag");
                        offline.fake = true;
                        host.stdin.write(frame({kind:RequestKind.Diagnose, config:offline, requestId:42}));
                    }
                } else if (response.kind == "profiles-saved") {
                    check(response.message == "", "salvataggio profili via Native Messaging");
                    profilesSaved = true;
                    host.stdin.write(frame({kind:RequestKind.LoadProfiles}));
                } else if (response.task == null) {
                    host.stdin.write(frame({kind:RequestKind.LoadProfiles}));
                } else if (response.task.status != TaskStatus.Running && response.task.config.assignmentId == "lab-17") {
                    check(response.task.status == TaskStatus.Succeeded && response.task.config.prompt == "Verifica\nè" &&
                        response.task.config.codexPath == fakePath && response.task.config.model == "demo" &&
                        response.task.config.directory == Path.join(root, "branch-repo"), "avvio nativo dalla ricezione validata");
                    host.stdin.write(frame({kind:RequestKind.Start, config:config("native")}));
                } else if (response.task.status != TaskStatus.Running) {
                    check(response.task.status == TaskStatus.Succeeded, "ciclo Native Messaging");
                    check(response.task.result == "Risultato: native", "risultato nativo");
                    verified = true;
                    host.stdin.end();
                }
            }
        });
        host.on("error", function(error:Dynamic) check(false, Std.string(error)));
        host.on("close", function(code:Null<Int>, _:Null<String>) {
            check(code == 0 && verified, "host nativo terminato");
            timedOut.stop();
            Fs.rmSync(root, {recursive:true, force:true});
            Process.stdout.write("Tutti i test superati.\n");
        });
        var request = frame({kind:RequestKind.Status});
        host.stdin.write(request.subarray(0, 2));
        host.stdin.write(request.subarray(2));
    }

    static function frame(message:Dynamic):Buffer {
        var body = Buffer.from(Json.stringify(message), "utf8");
        var header = Buffer.alloc(4);
        header.writeUInt32LE(body.length, 0);
        return Buffer.concat([header, body]);
    }

    static function check(condition:Bool, description:String):Void {
        if (!condition) throw "Test fallito: " + description;
        Process.stdout.write("OK: " + description + "\n");
    }
}
