import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

class MainApp extends Application.AppBase {

    function initialize() {
        AppBase.initialize();
    }

    function onStart(state as Dictionary?) as Void {
        // Daten frueh laden (mit Fallback auf leere Listen)
        StorageManager.getPrograms();
        StorageManager.getMeasurements();
        StorageManager.getQueue();
        // Offene Messungen beim App-Start nachsenden
        SyncManager.trySync();
    }

    function onStop(state as Dictionary?) as Void {
    }

    function getInitialView() as [WatchUi.Views] or [WatchUi.Views, WatchUi.InputDelegates] {
        var view = new HomeView();
        return [view, new HomeDelegate(view)];
    }
}

//! Navigation: immer genau ein Screen auf dem View-Stack (switchToView),
//! damit "F sehr lang -> Hauptmenue" aus jedem Screen sauber funktioniert.
//! Aufrufer muss vorher ButtonController.leave() aufrufen.
module Nav {
    function goHome() as Void {
        var v = new HomeView();
        WatchUi.switchToView(v, new HomeDelegate(v), WatchUi.SLIDE_IMMEDIATE);
    }

    function goCreateProgram() as Void {
        var v = new CreateProgramView(null);
        WatchUi.switchToView(v, new CreateProgramDelegate(v), WatchUi.SLIDE_IMMEDIATE);
    }

    function goRenameProgram(program as Program) as Void {
        var v = new CreateProgramView(program);
        WatchUi.switchToView(v, new CreateProgramDelegate(v), WatchUi.SLIDE_IMMEDIATE);
    }

    function goPrograms() as Void {
        var v = new ProgramListView();
        WatchUi.switchToView(v, new ProgramListDelegate(v), WatchUi.SLIDE_IMMEDIATE);
    }

    function goSelectProgram() as Void {
        var v = new SelectProgramView();
        WatchUi.switchToView(v, new SelectProgramDelegate(v), WatchUi.SLIDE_IMMEDIATE);
    }

    function goMorseTrainer(level as Number) as Void {
        var v = new MorseTrainerView(level);
        WatchUi.switchToView(v, new MorseTrainerDelegate(v), WatchUi.SLIDE_IMMEDIATE);
    }

    function goStopwatch(program as Program, startStep as Number) as Void {
        var v = new StopwatchView(program, startStep);
        WatchUi.switchToView(v, new StopwatchDelegate(v), WatchUi.SLIDE_IMMEDIATE);
    }
}
