package extension;

import shared.Protocol.Response;
import shared.Protocol.TaskStatus;
import shared.Protocol.TaskSafety;

typedef SidebarState = {
    var connected:Bool;
    var current:Null<Response>;
    var startPending:Bool;
    var profilesReady:Bool;
    var diskProfilesLoading:Bool;
    var branchesLoading:Bool;
    var diagnosing:Bool;
    var inboxTimedOut:Bool;
    var draft:Bool;
    var autoStart:Bool;
    var receiving:Bool;
    var polling:Bool;
    var baselineMissing:Bool;
    var chatPending:Bool;
    var chatBusy:Bool;
    var jsonDraft:Bool;
    var fake:Bool;
    var directory:String;
    var prompt:String;
}

typedef SidebarFeedback = {
    var message:String;
    var level:String;
}

class SidebarDecision {
    public final start:SidebarFeedback;
    public final canStart:Bool;
    public final automation:SidebarFeedback;
    public final unknown:Bool;
    public final canReceive:Bool;
    public final canPoll:Bool;
    public final canTogglePolling:Bool;
    public final canToggleAutoStart:Bool;

    public static function knownIdle(response:Response):Bool {
        return response != null && response.locked == false && response.canCancel == false &&
            (response.task == null || TaskSafety.inactive(response.task));
    }

    // Reading the inbox does not require confirmation of an unknown outcome.
    public static function runnerIdle(current:Response, connected:Bool, startPending:Bool):Bool {
        return connected && current != null && !current.locked && !current.canCancel && !startPending &&
            (current.task == null || current.task.status != TaskStatus.Running);
    }

    public function new(state:SidebarState) {
        var current = state.current;
        var verified = knownIdle(current);
        var profilesLoading = !state.profilesReady || state.diskProfilesLoading;
        var noDirectory = StringTools.trim(state.directory) == "";
        var running = current != null && current.canCancel;
        unknown = current != null && !running && current.task != null &&
            current.task.status == TaskStatus.Unknown && !verified;
        var reason = !state.connected ? "Connetti il runner locale." :
            state.startPending ? "Avvio in corso…" :
            profilesLoading ? "Caricamento profili…" :
            state.receiving ? "Ricezione incarico…" :
            state.branchesLoading ? "Lettura rami…" :
            state.chatBusy ? "Invio a ChatGPT in corso…" :
            state.chatPending ? "Invia o archivia la notifica prima di avviare." :
            state.diagnosing ? "Diagnostica in corso…" :
            unknown ? "Verifica il task precedente e sblocca il nuovo avvio." :
            !verified ? "Task attivo o stato non verificabile." :
            !state.fake && noDirectory ? "Indica una directory di lavoro." :
            state.jsonDraft ? "Importa l'incarico JSON o svuota il campo JSON." :
            StringTools.trim(state.prompt) == "" ? "Scrivi un incarico." : "";
        canStart = reason == "";
        var active = state.startPending || state.receiving || state.branchesLoading ||
            state.diagnosing || state.diskProfilesLoading || state.chatBusy;
        start = {message:reason, level:!state.connected ? "idle" : active ? "active" : "warn"};

        var idle = runnerIdle(current, state.connected, state.startPending);
        var checking = state.branchesLoading || state.diagnosing;
        canTogglePolling = state.connected && !profilesLoading && !state.fake && !noDirectory;
        var inboxReady = canTogglePolling && !state.receiving && idle && !checking;
        // A poll can observe a new ID even when a draft prevents importing it.
        canPoll = inboxReady && !state.chatPending;
        canReceive = inboxReady && !state.jsonDraft;
        // Always allow disarming, including during a pending request.
        canToggleAutoStart = state.autoStart || (state.polling && canReceive && verified && !state.chatPending && !state.draft);

        // Message priority differs from manual start and from the disarm rule.
        function status(message:String, level:String):SidebarFeedback {
            return {message:message, level:level};
        }
        if (!state.connected) automation = status("Ricezione disconnessa.", "idle");
        else if (state.fake) automation = status("Ricezione disponibile solo con Codex reale.", "idle");
        else if (profilesLoading) automation = status("Ricezione in attesa dei profili.", "warn");
        else if (noDirectory) automation = status("Ricezione in attesa della directory.", "warn");
        else if (state.receiving) {
            if (state.inboxTimedOut) automation = status("Ricezione in ritardo.", "warn");
            else automation = status(state.autoStart && state.baselineMissing ? "Verifica dell’incarico iniziale…" : "Lettura inbox…", "active");
        } else if (!idle) automation = status("Ricezione in attesa del runner.", "warn");
        else if (checking) automation = status("Ricezione in attesa delle verifiche.", "warn");
        else if (state.jsonDraft) automation = status("Ricezione manuale bloccata dal JSON.", "warn");
        else if (!state.polling) automation = status("Attiva la ricezione per l’avvio automatico.", "idle");
        else if (state.chatPending) automation = status("Ricezione automatica in pausa per la notifica.", "warn");
        else if (!verified) automation = status("Avvio automatico in attesa di verifica.", "warn");
        else if (state.draft) automation = status("Avvio automatico bloccato dai campi modificati.", "warn");
        else if (!state.autoStart) automation = status("Ricezione automatica attiva.", "active");
        else automation = status("Avvio automatico attivo per i nuovi ID.", "active");
    }
}
