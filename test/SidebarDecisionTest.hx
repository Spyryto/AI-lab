import extension.SidebarDecision;
import shared.Protocol.TaskStatus;

class SidebarDecisionTest {
    static function ready():SidebarState {
        return {
            connected:true, current:{kind:"status", task:null, message:"", locked:false, canCancel:false},
            profilesReady:true, diskProfilesLoading:false, branchesLoading:false, diagnosing:false,
            startPending:false, receiving:false, polling:true, inboxTimedOut:false,
            autoStart:false, baselineMissing:true, chatBusy:false, chatPending:false,
            draft:false, jsonDraft:false, fake:false, directory:"repo", prompt:"test"
        };
    }

    public static function run(check:(Bool, String)->Void):Void {
        var state = ready();
        function decide() return new SidebarDecision(state);
        function availability(start:Bool, receive:Bool, toggle:Bool, label:String) {
            var result = decide();
            check(result.canStart == start && result.canReceive == receive &&
                result.canToggleAutoStart == toggle, label);
        }
        availability(true, true, true, "runner libero");
        state.current.locked = true;
        availability(false, false, false, "lock senza task");
        state.current.locked = false;
        state.current.canCancel = true;
        availability(false, false, false, "annullabile senza task");
        state.current.canCancel = false;
        state.current.task = {
            id:"a", status:TaskStatus.Running, config:null, startedAt:0, durationMs:0,
            exitCode:null, threadId:null, usage:null, result:"", stdoutTail:"", stderrTail:"", detail:""
        };
        availability(false, false, false, "in corso anche senza annullamento");
        state.current.task.status = TaskStatus.Unknown;
        state.current.task.inactiveConfirmedFor = "b";
        availability(false, true, false, "conferma per altro ID");
        check(decide().unknown && decide().automation.message == "Avvio automatico in attesa di verifica.", "esito ignoto");
        state.current.task.inactiveConfirmedFor = "a";
        availability(true, true, true, "conferma per ID corrente");

        state = ready();
        state.draft = true;
        availability(true, true, false, "campi modificati");
        state.jsonDraft = true;
        availability(false, false, false, "bozza JSON");
        check(decide().canPoll, "polling con JSON");
        state.chatPending = true;
        check(!decide().canPoll && decide().automation.message == "Ricezione manuale bloccata dal JSON." &&
            decide().start.message == "Invia o archivia la notifica prima di avviare.", "priorità distinte");
        state.jsonDraft = false;
        availability(false, true, false, "notifica e ricezione manuale");
        state.chatBusy = true;
        check(decide().start.message == "Invio a ChatGPT in corso…" && decide().start.level == "active", "invio prima di notifica");

        state = ready();
        state.polling = false;
        availability(true, true, false, "polling disattivato");
        state.directory = " ";
        availability(false, false, false, "directory vuota");
        state.fake = true;
        availability(true, false, false, "profilo simulato");
        state.profilesReady = false;
        availability(false, false, false, "profili non pronti");
        check(decide().start.message == "Caricamento profili…" && decide().automation.level == "idle", "profilo simulato prima del caricamento");

        state = ready();
        state.receiving = true;
        state.autoStart = true;
        availability(false, false, true, "disarmo durante la ricezione");
        check(decide().automation.message == "Verifica dell’incarico iniziale…", "prima lettura");
        state.inboxTimedOut = true;
        check(!decide().canPoll && decide().automation.message == "Ricezione in ritardo.", "timeout mantiene la richiesta");
        state.diskProfilesLoading = true;
        check(decide().automation.message == "Ricezione in attesa dei profili.", "profili prima del timeout");
        state.connected = false;
        check(decide().start.level == "idle" && decide().automation.level == "idle", "disconnessione prioritaria");
    }
}
