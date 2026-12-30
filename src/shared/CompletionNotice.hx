package shared;

import shared.Protocol.TaskState;
import shared.Protocol.TaskStatus;

class CompletionNotice {
    var taskId:Null<String>;
    public var pending(default, null):Null<String>;

    public function new() {}

    public function track(id:String):Void {
        taskId = id;
        pending = null;
    }

    public function observe(task:TaskState):Void {
        if (task.id != taskId) return;
        var status = switch (task.status) {
            case TaskStatus.Succeeded: "completato";
            case TaskStatus.Failed: "non riuscito";
            case TaskStatus.Interrupted: "processo locale interrotto";
            case TaskStatus.Running, TaskStatus.Unknown: null;
        };
        if (status == null) return;
        taskId = null; // Repeated snapshots must not create another notice.
        var name = task.config.fake == true ? "Fake Codex (test offline)" : "Codex";
        pending = "AI-lab: " + name + " · " + status + ".";
        if (task.config.cloud && task.status == TaskStatus.Interrupted)
            pending += " Il task Cloud potrebbe essere ancora attivo.";
        pending += " Task: " + task.id + " · " + Std.int(task.durationMs / 1000) + " s.";
        if (task.threadId != null && ~/^[a-zA-Z0-9_-]+$/.match(task.threadId)) pending += " Thread: " + task.threadId + ".";
    }

    public function consume():Void {
        pending = null;
    }
}
