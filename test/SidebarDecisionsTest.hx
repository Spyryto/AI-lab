import extension.SidebarDecisions;
import extension.SidebarDecisions.SidebarState;
import shared.Protocol.TaskStatus;

class SidebarDecisionsTest {
    static function ready():SidebarState {
        return {
            current:{kind:"state", locked:false, canCancel:false, task:null, message:""},
            connected:true, startPending:false, profilesReady:true, diskProfilesLoading:false,
            receiving:false, inboxTimedOut:false, branchesLoading:false, diagnosing:false,
            chatBusy:false, chatPending:false, fake:false, directory:"repo", prompt:"task",
            jsonDraft:false, draft:false, polling:true, autoStart:false, hasArmedOrigin:false
        };
    }

    public static function run(check:(Bool, String)->Void):Void {
        var state = ready();
        function decide() return new SidebarDecisions(state);
        function blocked(label:String) {
            var result = decide();
            check(result.startReason != "" && !result.canReceive && !result.canPoll &&
                !result.canToggleAutoStart, label);
        }
        var result = decide();
        check(result.startReason == "" && result.canReceive && result.canPoll &&
            result.canToggleAutoStart && result.automation.level == "active", "runner libero");
        state.current.locked = true;
        blocked("lock senza task");
        state.current.locked = false;
        state.current.canCancel = true;
        blocked("annullamento disponibile senza task");
        state.current.canCancel = false;
        state.current.task = {
            id:"one", status:Running, startedAt:0, durationMs:0, exitCode:null,
            config:{directory:"repo", prompt:"task", model:"", codexPath:"", cloud:false, environment:""},
            threadId:null, usage:null, result:"", stdoutTail:"", stderrTail:"", detail:""
        };
        blocked("task in corso senza lock");
        state.current.task.status = Unknown;
        state.current.task.inactiveConfirmedFor = "other";
        result = decide();
        check(result.needsUnlock && result.canReceive && result.canPoll && !result.canToggleAutoStart &&
            result.startReason == "Verifica il task precedente e sblocca il nuovo avvio.",
            "conferma di un altro task");
        state.current.task.inactiveConfirmedFor = "one";
        check(decide().startReason == "" && decide().canToggleAutoStart, "conferma corrispondente");
        state.current = null;
        blocked("stato assente");

        state = ready();
        state.chatPending = true;
        result = decide();
        check(result.canReceive && !result.canPoll && !result.canToggleAutoStart &&
            result.startReason == "Invia o archivia la notifica prima di avviare.", "notifica pendente");
        state.chatBusy = true;
        check(decide().startReason == "Invio a ChatGPT in corso…", "invio prima della notifica");
        state.chatPending = false;
        check(decide().canPoll && decide().canToggleAutoStart, "invio senza notifica pendente");
        state.chatBusy = false;
        state.prompt = " ";
        state.draft = true;
        check(decide().canReceive && !decide().canToggleAutoStart && decide().canPoll, "bozza nei campi");
        state.jsonDraft = true;
        result = decide();
        check(!result.canReceive && result.canPoll &&
            result.startReason == "Importa l'incarico JSON o svuota il campo JSON.", "JSON prima del prompt");
        state.polling = false;
        check(decide().automation.message == "Ricezione manuale bloccata dal JSON.", "JSON prima del timer");
        state.jsonDraft = false;
        state.draft = false;
        check(decide().startReason == "Scrivi un incarico." && !decide().canToggleAutoStart &&
            decide().automation.level == "idle", "timer spento");
        state.polling = true;
        check(decide().canToggleAutoStart, "automazione senza prompt locale");

        state = ready();
        state.directory = "  ";
        blocked("directory vuota");
        state.fake = true;
        check(decide().startReason == "" && !decide().canTogglePolling && !decide().canReceive,
            "profilo fake senza directory");
        state.profilesReady = false;
        check(decide().startReason == "Caricamento profili…" && decide().startLevel == "warn" &&
            decide().automation.message == "Ricezione disponibile solo con Codex reale.", "priorità distinte");
        state.connected = false;
        state.startPending = true;
        check(decide().startLevel == "idle" && decide().startReason == "Connetti il runner locale.",
            "disconnessione prima di avvio e profili");

        state = ready();
        state.diskProfilesLoading = true;
        blocked("profili su disco");
        state.diskProfilesLoading = false;
        state.diagnosing = true;
        blocked("diagnostica");
        state.branchesLoading = true;
        check(decide().startReason == "Lettura rami…", "rami prima della diagnostica");
        state.receiving = true;
        state.autoStart = true;
        result = decide();
        check(result.canToggleAutoStart && !result.canPoll && result.startReason == "Ricezione incarico…" &&
            result.automation.message == "Verifica dell’incarico iniziale…", "disarmo durante la verifica");
        state.hasArmedOrigin = true;
        check(decide().automation.message == "Lettura inbox…", "origine già stabilita");
        state.inboxTimedOut = true;
        check(decide().automation.level == "warn" && !decide().canReceive, "timeout non libera la ricezione");
    }
}
