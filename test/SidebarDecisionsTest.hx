import extension.SidebarDecisions;
import extension.SidebarDecisions.SidebarState;
import shared.Protocol.TaskState;

class SidebarDecisionsTest {
    static function ready():SidebarState {
        return {
            current:{kind:"state", locked:false, canCancel:false, task:null, message:""},
            connected:true, startPending:false, profilesReady:true, diskProfilesLoading:false,
            receiving:false, inboxTimedOut:false, branchesLoading:false, diagnosing:false,
            chatBusy:false, chatPending:false, fake:false, hasDirectory:true, hasPrompt:true,
            jsonDraft:false, draft:false, polling:true, autoStart:false, originEstablished:false
        };
    }

    public static function run(check:(Bool, String)->Void):Void {
        var state = ready();
        function expect(start:Bool, receive:Bool, poll:Bool, toggle:Bool, label:String) {
            var result = new SidebarDecisions(state);
            check(result.canStart == start && result.canReceive == receive &&
                result.canPoll == poll && result.canToggleAutoStart == toggle, label);
            if (receive) check(result.receive.message == "" && result.receive.level == "idle",
                "Ricevi senza motivo: " + label);
        }
        function messages(start:String, automation:String, startLevel:String, automationLevel:String) {
            var result = new SidebarDecisions(state);
            check(result.start.message == start && result.start.level == startLevel, "Avvia: " + start);
            check(result.automation.message == automation && result.automation.level == automationLevel,
                "Automazione: " + automation);
        }

        expect(true, true, true, true, "runner libero");
        state.hasPrompt = false;
        expect(false, true, true, true, "prompt necessario solo per Avvia");
        state.jsonDraft = true;
        expect(false, false, true, false, "JSON non impedisce il polling");
        state.chatPending = true;
        expect(false, false, false, false, "notifica e JSON");
        messages("Invia o archivia la notifica prima di avviare.", "Ricezione manuale bloccata dal JSON.", "warn", "warn");
        state.jsonDraft = false;
        state.chatBusy = true;
        expect(false, true, false, false, "notifica in invio consente Ricevi");
        messages("Invio a ChatGPT in corso…", "Ricezione automatica in pausa per la notifica.", "active", "warn");
        state.chatPending = false;
        expect(false, true, true, true, "invio e notifica pendente sono distinti");
        state.chatBusy = false;
        state.hasPrompt = true;
        state.draft = true;
        expect(true, true, true, false, "campi modificati");
        state.polling = false;
        messages("", "Attiva la ricezione per l’avvio automatico.", "warn", "idle");
        expect(true, true, true, false, "timer spento e campi modificati");

        state = ready();
        state.current.locked = true;
        expect(false, false, false, false, "lock senza task");
        state.current.locked = false;
        state.current.canCancel = true;
        expect(false, false, false, false, "annullamento disponibile senza task");
        state.current.canCancel = false;
        var task:TaskState = {
            id:"one", status:Running, startedAt:0, durationMs:0, exitCode:null, threadId:null,
            usage:null, result:"", stdoutTail:"", stderrTail:"", detail:"",
            config:{directory:"repo", prompt:"test", codexPath:"", model:"", cloud:false, environment:""}
        };
        state.current.task = task;
        expect(false, false, false, false, "running senza lock e senza annullamento");
        task.status = Unknown;
        task.inactiveConfirmedFor = "other";
        expect(false, true, true, false, "conferma per altro task");
        messages("Verifica il task precedente e sblocca il nuovo avvio.", "Avvio automatico in attesa di verifica.", "warn", "warn");
        task.inactiveConfirmedFor = task.id;
        expect(true, true, true, true, "inattività confermata per lo stesso task");
        state.current = null;
        expect(false, false, false, false, "connessione senza stato");

        state = ready();
        state.hasDirectory = false;
        expect(false, false, false, false, "directory assente");
        state.fake = true;
        expect(true, false, false, false, "profilo fake senza directory");
        state.profilesReady = false;
        messages("Caricamento profili…", "Ricezione disponibile solo con Codex reale.", "warn", "idle");
        state = ready();
        state.diagnosing = true;
        state.branchesLoading = true;
        expect(false, false, false, false, "verifiche in corso");
        messages("Lettura rami…", "Ricezione in attesa delle verifiche.", "active", "warn");
        state.receiving = true;
        state.autoStart = true;
        expect(false, false, false, true, "revoca sempre disponibile");
        messages("Ricezione incarico…", "Verifica dell’incarico iniziale…", "active", "active");
        state.originEstablished = true;
        messages("Ricezione incarico…", "Lettura inbox…", "active", "active");
        state.inboxTimedOut = true;
        messages("Ricezione incarico…", "Ricezione in ritardo.", "active", "warn");
        state.diskProfilesLoading = true;
        messages("Caricamento profili…", "Ricezione in attesa dei profili.", "active", "warn");
        state.startPending = true;
        messages("Avvio in corso…", "Ricezione in attesa dei profili.", "active", "warn");
        state.connected = false;
        messages("Connetti il runner locale.", "Ricezione disconnessa.", "idle", "idle");

        function blocked(message:String, level:String) {
            var result = new SidebarDecisions(state);
            check(!result.canReceive && result.receive.message == message && result.receive.level == level,
                "Ricevi: " + message);
        }

        // Remove one blocker at a time to check precedence even when several overlap.
        state = ready();
        state.connected = false;
        state.fake = true;
        state.profilesReady = false;
        state.hasDirectory = false;
        state.receiving = true;
        state.inboxTimedOut = true;
        state.current.locked = true;
        state.branchesLoading = true;
        state.jsonDraft = true;
        blocked("Ricezione disconnessa.", "idle");
        state.connected = true;
        blocked("Ricezione disponibile solo con Codex reale.", "idle");
        state.fake = false;
        blocked("Ricezione in attesa dei profili.", "warn");
        state.profilesReady = true;
        blocked("Ricezione in attesa della directory.", "warn");
        state.hasDirectory = true;
        blocked("Ricezione in ritardo.", "warn");
        state.inboxTimedOut = false;
        blocked("Lettura inbox…", "active");
        state.autoStart = true;
        blocked("Verifica dell’incarico iniziale…", "active");
        state.receiving = false;
        blocked("Ricezione in attesa del runner.", "warn");
        state.current.locked = false;
        blocked("Ricezione in attesa delle verifiche.", "warn");
        state.branchesLoading = false;
        state.diagnosing = true;
        blocked("Ricezione in attesa delle verifiche.", "warn");
        state.diagnosing = false;
        blocked("Ricezione manuale bloccata dal JSON.", "warn");
    }
}
