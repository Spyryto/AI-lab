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
    var hasDirectory:Bool;
    var hasPrompt:Bool;
    var jsonDraft:Bool;
    var draft:Bool;
    var polling:Bool;
    var autoStart:Bool;
    var originEstablished:Bool;
}

private typedef Feedback = {
    var message:String;
    var level:String;
}

class SidebarDecisions {
    public final running:Bool;
    public final needsConfirmation:Bool;
    public final profilesAvailable:Bool;
    public final start:Feedback;
    public final canStart:Bool;
    public final receive:Feedback;
    public final canReceive:Bool;
    public final canPoll:Bool;
    public final canTogglePolling:Bool;
    public final canToggleAutoStart:Bool;
    public final automation:Feedback;

    public static function knownIdle(response:Null<Response>):Bool {
        return response != null && response.locked == false && response.canCancel == false &&
            (response.task == null || TaskSafety.inactive(response.task));
    }

    // Reading the inbox does not require confirmation of an unknown outcome.
    public static function runnerIdle(connected:Bool, current:Null<Response>, startPending:Bool):Bool {
        return connected && current != null && !current.locked && !current.canCancel && !startPending &&
            (current.task == null || current.task.status != TaskStatus.Running);
    }

    public function new(state:SidebarState) {
        var current = state.current;
        var verified = knownIdle(current);
        running = current != null && current.canCancel;
        needsConfirmation = current != null && !running && current.task != null &&
            current.task.status == TaskStatus.Unknown && !verified;
        profilesAvailable = state.profilesReady && !state.diskProfilesLoading;

        var active = state.startPending || state.receiving || state.branchesLoading ||
            state.diagnosing || state.diskProfilesLoading || state.chatBusy;
        start = {message:startReason(state, verified), level:!state.connected ? "idle" : active ? "active" : "warn"};
        canStart = start.message == "";

        // Each stage adds restrictions to the preceding stage, preserving message priority.
        var block = pollingSetupBlock(state);
        canTogglePolling = block == null;
        if (block == null) block = receiveBlock(state);
        canPoll = block == null && !state.chatPending;
        if (block == null && state.jsonDraft) block = feedback("Ricezione manuale bloccata dal JSON.", "warn");
        canReceive = block == null;
        receive = block != null ? block : feedback("", "idle");
        if (block == null) block = armingBlock(state, verified);
        // An armed checkbox must remain available for revoking consent.
        canToggleAutoStart = state.autoStart || block == null;
        automation = block != null ? block : feedback(state.autoStart ?
            "Avvio automatico attivo per i nuovi ID." : "Ricezione automatica attiva.", "active");
    }

    function startReason(state:SidebarState, verified:Bool):String {
        if (!state.connected) return "Connetti il runner locale.";
        if (state.startPending) return "Avvio in corso…";
        if (!profilesAvailable) return "Caricamento profili…";
        if (state.receiving) return "Ricezione incarico…";
        if (state.branchesLoading) return "Lettura rami…";
        if (state.chatBusy) return "Invio a ChatGPT in corso…";
        if (state.chatPending) return "Invia o archivia la notifica prima di avviare.";
        if (state.diagnosing) return "Diagnostica in corso…";
        if (needsConfirmation) return "Verifica il task precedente e sblocca il nuovo avvio.";
        if (!verified) return "Task attivo o stato non verificabile.";
        if (!state.fake && !state.hasDirectory) return "Indica una directory di lavoro.";
        if (state.jsonDraft) return "Importa l'incarico JSON o svuota il campo JSON.";
        if (!state.hasPrompt) return "Scrivi un incarico.";
        return "";
    }

    function pollingSetupBlock(state:SidebarState):Null<Feedback> {
        if (!state.connected) return feedback("Ricezione disconnessa.", "idle");
        if (state.fake) return feedback("Ricezione disponibile solo con Codex reale.", "idle");
        if (!profilesAvailable) return feedback("Ricezione in attesa dei profili.", "warn");
        if (!state.hasDirectory) return feedback("Ricezione in attesa della directory.", "warn");
        return null;
    }

    static function receiveBlock(state:SidebarState):Null<Feedback> {
        if (state.receiving) {
            if (state.inboxTimedOut) return feedback("Ricezione in ritardo.", "warn");
            return feedback(state.autoStart && !state.originEstablished ?
                "Verifica dell’incarico iniziale…" : "Lettura inbox…", "active");
        }
        if (!runnerIdle(state.connected, state.current, state.startPending))
            return feedback("Ricezione in attesa del runner.", "warn");
        if (state.branchesLoading || state.diagnosing)
            return feedback("Ricezione in attesa delle verifiche.", "warn");
        return null;
    }

    static function armingBlock(state:SidebarState, verified:Bool):Null<Feedback> {
        if (!state.polling) return feedback("Attiva la ricezione per l’avvio automatico.", "idle");
        if (state.chatPending) return feedback("Ricezione automatica in pausa per la notifica.", "warn");
        if (!verified) return feedback("Avvio automatico in attesa di verifica.", "warn");
        if (state.draft) return feedback("Avvio automatico bloccato dai campi modificati.", "warn");
        return null;
    }

    static function feedback(message:String, level:String):Feedback {
        return {message:message, level:level};
    }
}
