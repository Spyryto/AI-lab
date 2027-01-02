package extension;

import shared.Protocol.Response;
import shared.Protocol.TaskSafety;
import shared.Protocol.TaskStatus;

typedef SidebarState = {
    var current:Null<Response>;
    var connected:Bool;
    var startPending:Bool;
    var profilesReady:Bool;
    var diskProfilesLoading:Bool;
    var receiving:Bool;
    var inboxTimedOut:Bool;
    var branchesLoading:Bool;
    var diagnosing:Bool;
    var chatBusy:Bool;
    var chatPending:Bool;
    var fake:Bool;
    var directory:String;
    var prompt:String;
    var jsonDraft:Bool;
    var draft:Bool;
    var polling:Bool;
    var autoStart:Bool;
    var hasArmedOrigin:Bool;
}

private typedef Notice = {
    var message:String;
    var level:String;
}

class SidebarDecisions {
    public final startReason:String;
    public final startLevel:String;
    public final needsUnlock:Bool;
    public final canTogglePolling:Bool;
    public final canReceive:Bool;
    public final receiveReason:Notice;
    public final canPoll:Bool;
    public final canToggleAutoStart:Bool;
    public final automation:Notice;

    public static function knownIdle(response:Response):Bool {
        return response != null && response.locked == false && response.canCancel == false &&
            (response.task == null || TaskSafety.inactive(response.task));
    }

    // Reading the inbox does not require confirmation of an unknown task outcome.
    public static function runnerAvailable(connected:Bool, current:Null<Response>, startPending:Bool):Bool {
        return connected && current != null && !current.locked && !current.canCancel && !startPending &&
            (current.task == null || current.task.status != TaskStatus.Running);
    }

    public function new(state:SidebarState) {
        var current = state.current;
        var verified = knownIdle(current);
        needsUnlock = current != null && !current.canCancel && current.task != null &&
            current.task.status == TaskStatus.Unknown && !verified;
        var waitingProfiles = !state.profilesReady || state.diskProfilesLoading;
        var missingDirectory = StringTools.trim(state.directory) == "";
        startReason = !state.connected ? "Connetti il runner locale." :
            state.startPending ? "Avvio in corso…" :
            waitingProfiles ? "Caricamento profili…" :
            state.receiving ? "Ricezione incarico…" :
            state.branchesLoading ? "Lettura rami…" :
            state.chatBusy ? "Invio a ChatGPT in corso…" :
            state.chatPending ? "Invia o archivia la notifica prima di avviare." :
            state.diagnosing ? "Diagnostica in corso…" :
            needsUnlock ? "Verifica il task precedente e sblocca il nuovo avvio." :
            !verified ? "Task attivo o stato non verificabile." :
            !state.fake && missingDirectory ? "Indica una directory di lavoro." :
            state.jsonDraft ? "Importa l'incarico JSON o svuota il campo JSON." :
            StringTools.trim(state.prompt) == "" ? "Scrivi un incarico." : "";
        var active = state.startPending || state.receiving || state.branchesLoading ||
            state.diagnosing || state.diskProfilesLoading || state.chatBusy;
        startLevel = !state.connected ? "idle" : active ? "active" : "warn";

        // Each stage keeps the first applicable notice for the commands that follow.
        var block:Null<Notice> = null;
        if (!state.connected) block = notice("Ricezione disconnessa.", "idle");
        else if (state.fake) block = notice("Ricezione disponibile solo con Codex reale.", "idle");
        else if (waitingProfiles) block = notice("Ricezione in attesa dei profili.");
        else if (missingDirectory) block = notice("Ricezione in attesa della directory.");
        canTogglePolling = block == null;

        if (canTogglePolling) {
            if (state.receiving) {
                if (state.inboxTimedOut) block = notice("Ricezione in ritardo.");
                else block = notice(state.autoStart && !state.hasArmedOrigin ?
                    "Verifica dell’incarico iniziale…" : "Lettura inbox…", "active");
            } else if (!runnerAvailable(state.connected, current, state.startPending)) {
                block = notice("Ricezione in attesa del runner.");
            } else if (state.branchesLoading || state.diagnosing) {
                block = notice("Ricezione in attesa delle verifiche.");
            }
        }
        // Polling may announce a new ID with a JSON draft, but pauses for pending delivery.
        canPoll = block == null && !state.chatPending;
        if (block == null && state.jsonDraft) block = notice("Ricezione manuale bloccata dal JSON.");
        canReceive = block == null;
        receiveReason = canReceive ? notice("", "idle") : block;

        if (canReceive) {
            if (!state.polling) block = notice("Attiva la ricezione per l’avvio automatico.", "idle");
            else if (state.chatPending) block = notice("Ricezione automatica in pausa per la notifica.");
            else if (!verified) block = notice("Avvio automatico in attesa di verifica.");
            else if (state.draft) block = notice("Avvio automatico bloccato dai campi modificati.");
        }
        // Disarming must remain possible while a request is pending.
        canToggleAutoStart = state.autoStart || block == null;
        automation = block != null ? block : notice(state.autoStart ?
            "Avvio automatico attivo per i nuovi ID." : "Ricezione automatica attiva.", "active");
    }

    static function notice(message:String, level:String = "warn"):Notice {
        return {message:message, level:level};
    }
}
