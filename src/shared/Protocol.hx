package shared;

enum abstract TaskStatus(String) to String {
    var Running = "running";
    var Succeeded = "succeeded";
    var Failed = "failed";
    var Interrupted = "interrupted";
    var Unknown = "unknown";
}

typedef TaskConfig = {
    @:optional var assignmentId:String;
    var directory:String;
    var prompt:String;
    var codexPath:String;
    var model:String;
    var cloud:Bool;
    var environment:String;
    @:optional var fake:Bool;
    @:optional var skipGitRepoCheck:Bool;
    @:optional var branch:String;
    @:optional var branchCommit:String;
}

typedef Assignment = {
    var id:String;
    var prompt:String;
    var model:String;
    var branch:String;
}

typedef RemoteBranch = {
    var name:String;
    var commit:String;
}

typedef Profile = {
    var id:String;
    var name:String;
    var config:TaskConfig;
}

typedef ProfileData = {
    var items:Array<Profile>;
    var selected:String;
}

typedef Usage = {
    var input_tokens:Null<Int>;
    var output_tokens:Null<Int>;
    var cached_input_tokens:Null<Int>;
}

class TaskSafety {
    public static function inactive(task:TaskState):Bool {
        return switch (task.status) {
            case Succeeded, Failed, Interrupted: true;
            case Unknown: task.id != null && task.inactiveConfirmedFor == task.id;
            default: false;
        }
    }
}

typedef TaskState = {
    @:optional var inactiveConfirmedFor:String;
    var id:String;
    var config:TaskConfig;
    var status:TaskStatus;
    var startedAt:Float;
    var durationMs:Float;
    var exitCode:Null<Int>;
    var threadId:Null<String>;
    var usage:Null<Usage>;
    var result:String;
    var stdoutTail:String;
    var stderrTail:String;
    var detail:String;
}

enum abstract RequestKind(String) to String {
    var PrepareUpdate = "prepare-update";
    var InstallUpdate = "install-update";
    var CheckUpdate = "check-update";
    var Status = "status";
    var Start = "start";
    var StartAutomatic = "start-automatic";
    var Cancel = "cancel";
    var Acknowledge = "acknowledge";
    var Diagnose = "diagnose";
    var Branches = "branches";
    var Receive = "receive";
    var LoadProfiles = "load-profiles";
    var SaveProfiles = "save-profiles";
}

typedef UpdateOffer = {
    var current:String;
    var available:String;
    var target:String;
}

typedef Request = {
    @:optional var offer:UpdateOffer;
    @:optional var taskId:String;
    @:optional var originKey:String;
    var kind:RequestKind;
    @:optional var config:TaskConfig;
    @:optional var requestId:Int;
    @:optional var profiles:ProfileData;
}

typedef Response = {
    @:optional var offer:UpdateOffer;
    @:optional var phase:String;
    @:optional var alreadyStarted:Bool;
    @:optional var originKey:String;
    var kind:String;
    var task:Null<TaskState>;
    var message:String;
    var locked:Bool;
    var canCancel:Bool;
    @:optional var diagnostics:DiagnosticReport;
    @:optional var branches:Array<RemoteBranch>;
    @:optional var assignment:Assignment;
    @:optional var profiles:ProfileData;
    @:optional var requestId:Int;
}

typedef Check = {
    var level:String;
    var detail:String;
}

typedef DiagnosticReport = {
    var codex:Check;
    var repository:Check;
}
