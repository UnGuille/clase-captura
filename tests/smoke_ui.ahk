#Requires AutoHotkey v2.0
; Sólo en el escritorio desechable del runner de GitHub. Nunca en el del usuario.
if EnvGet("CI") != "true" || EnvGet("CLASE_CAPTURA_DATA") = ""
    ExitApp(2)
OnError(SmokeError)
SetTimer(SmokeRun,-800)
#Include %A_ScriptDir%\ClaseCaptura.ahk

SmokeError(err,mode) {
    FileAppend(err.Message "`n" err.Stack "`n",EnvGet("CLASE_CAPTURA_DATA") "\smoke-error.txt","UTF-8")
    ExitApp(1)
}

SmokeAssert(condition,text) {
    if !condition
        throw Error(text)
}

SmokeWait(app) {
    task := app.historyTask
    began := A_TickCount
    while IsObject(app.historyTask) {
        Sleep(100)
        app.PollHistory()
        SmokeAssert(A_TickCount-began < 30000,"El historial no terminó.")
    }
    SmokeAssert(!FileExist(app.data "\smoke-error.txt"),"Error asíncrono.")
    if IsObject(task)
        SmokeAssert(IniRead(task.dir "\estado.ini","estado","state","") = "done",app.historyStatus.Text)
}

SmokeImage(app,window,name) {
    window.Show(),Sleep(200)
    command := 'powershell.exe -NoProfile -ExecutionPolicy Bypass -File "' A_ScriptDir '\__capturar_ci.ps1" -Handle ' window.Hwnd ' -Destino "' app.data '\' name '.png"'
    SmokeAssert(RunWait(command,A_ScriptDir,"Hide") = 0,"No se pudo crear la imagen de " name)
}

SmokeRun() {
    global Captura
    app := Captura
    SmokeAssert(IsObject(app),"No se creó la aplicación.")
    if IsObject(app.setupJob) {
        SetTimer(SmokeRun,-400)
        return
    }
    app.cfg["output"] := app.data "\sesiones"
    app.ShowMain(true)
    app.ShowSessions(),SmokeWait(app)
    SmokeAssert(app.historyShown.Length = 20,"El historial debe incluir más de doce sesiones.")
    app.sessionsWindow.Show("w868 h534"),Sleep(100)
    app.historySearch.Value := "Cliente 05",app.FilterHistory()
    SmokeAssert(app.historyShown.Length = 1,"Búsqueda incorrecta.")
    item := app.HistoryCurrent()
    SmokeAssert(app.StartHistory("rename",item.path,"Decisiones del cliente"),"No se inició el cambio de nombre: " app.lastMessage)
    SmokeWait(app)
    SmokeAssert(IniRead(item.path "\proyecto.ini","estado","title","") = "Decisiones del cliente","Nombre no guardado: " app.historyStatus.Text)
    app.historySearch.Value := "Decisiones",app.FilterHistory()
    SmokeAssert(app.historyShown.Length = 1,"Nombre guardado, pero no se encontró en la búsqueda: " app.historyStatus.Text " · " app.historyRows.Length " sesiones")
    app.HistoryDelete(),SmokeAssert(IsObject(app.historyDeleteWnd),"No se abrió la selección de eliminación.")
    app.CloseHistoryDelete()
    app.StartHistory("trash_audio",item.path),SmokeWait(app)
    SmokeAssert(!FileExist(item.path "\audio.flac") && FileExist(item.path "\transcripcion.txt"),"Eliminar audio debe conservar texto.")
    app.historyFilter.Choose(4),app.FilterHistory()
    SmokeAssert(app.historyShown.Length = 1,"Falta audio en la papelera.")
    app.HistoryOpen(),SmokeWait(app)
    SmokeAssert(FileExist(item.path "\audio.flac"),"No se restauró el audio.")
    app.historySearch.Value := "",app.historyFilter.Choose(1),app.FilterHistory()
    SmokeAssert(app.historyShown.Length = 20,"No se conservaron las sesiones.")
    ; Carpetas: se crean, se asignan, se renombran, se recuerdan y se quitan sin perder sesiones.
    first := app.historyShown[1].path
    app.OpenPicker([first]),app.pickerSearch.Value := "Cliente Norte",app.RefreshPicker(true),app.PickerAccept()
    SmokeAssert(app.FolderOf(first) = "Cliente Norte" && IsObject(app.styleWindow),"No se creó la carpeta para la sesión.")
    app.SetStyle("emoji","💼"),app.SetStyle("color","3EA6FF"),SmokeImage(app,app.styleWindow,"carpeta"),app.CloseStyle()
    for item in [["Clases","🎓","4CD97B"],["Ideas","💡","FFD23F"],["Robótica","🤖","B18CFF"]]
        app.CreateFolder(item[1],item[2],item[3])
    for i,item in app.historyShown
        if i > 1 && i < 14
            app.AssignFolder([item.path],["Clases","Ideas","Robótica","Cliente Norte"][Mod(i,4)+1])
    app.folderView := "Clases",app.FilterHistory()
    SmokeAssert(app.historyShown.Length = 3,"El filtro de carpeta muestra " app.historyShown.Length " sesiones.")
    app.OpenPicker([first]),app.pickerSearch.Value := "robotica",app.RefreshPicker(true)
    SmokeAssert(app.buttons[app.pickerGrid.Hwnd].items[1].name = "Robótica","Buscar carpetas debe ignorar los acentos.")
    app.pickerSearch.Value := "",app.RefreshPicker(true),SmokeImage(app,app.pickerWindow,"carpetas"),app.pickerWindow.Hide()
    app.RenameFolder("Clases","Clases 2027"),app.PinFolder("Clases 2027"),app.FileNewSession("C:\demo\sesion-nueva"),app.InitFolders()
    SmokeAssert(app.FolderOf("C:\demo\sesion-nueva") = "Clases 2027" && app.StyleOf("Clases 2027").emoji = "🎓","Las carpetas no se conservaron al releerlas.")
    app.AssignFolder(["C:\demo\sesion-nueva"],""),app.CreateFolder("Vacía"),app.DeleteFolder("Vacía"),app.PinFolder("")
    SmokeAssert(app.folders.Length = 4 && app.FolderOf(first) = "Cliente Norte","Quitar una carpeta no debe afectar a las demás.")
    app.folderView := "",app.FilterHistory(),SmokeAssert(app.historyShown.Length = 20,"Organizar no debe ocultar sesiones.")
    ; Teclas a la vista: la guía y el interruptor que las quita.
    app.ShowKeys(),SmokeImage(app,app.keysWindow,"teclas"),app.keysWindow.Hide()
    height := app.sizes["main"].h
    app.ToggleKeys(0),SmokeAssert(app.sizes["main"].h = height-34 && !app.mainKeys.Visible,"Las teclas deben poder ocultarse.")
    app.ToggleKeys(1),SmokeAssert(app.sizes["main"].h = height && app.mainKeys.Visible,"Las teclas deben volver.")
    app.HistoryOpen(),SmokeAssert(IsObject(app.review),"No se abrió el editor desde el historial.")
    app.CloseReview()
    app.OpenSettings(),app.settings.Hide()
    app.OpenRecording()
    app.recordScreen.Value := 1,app.recordSystem.Value := 1,app.recordMic.Value := 1
    app.RefreshRecording()
    choices := app.ReadRecordingChoices()
    SmokeAssert(choices["screen"] = 1 && choices["audio"] = "both","Pantalla, reunión y micrófono deben poder combinarse.")
    app.recordMic.Value := 0
    SmokeAssert(app.ReadRecordingChoices()["audio"] = "system","El micrófono debe poder desactivarse por separado.")
    app.recordSystem.Value := 0,app.recordScreen.Value := 0
    app.RefreshRecording()
    SmokeAssert(!app.recordStart.Enabled,"No debe iniciarse una captura sin pantalla ni audio.")
    app.recordSystem.Value := 1,app.recordScreen.Value := 1,app.recordMic.Value := 1
    app.RefreshRecording()
    app.recordingWindow.Hide()
    SmokeAssert(app.CanUpdateNow(),"La aplicación libre debe poder actualizarse.")
    app.dirty := true
    SmokeAssert(!app.CanUpdateNow(),"No actualizar durante una edición pendiente.")
    app.dirty := false,app.settingsDirty := true
    SmokeAssert(!app.CanUpdateNow(),"No actualizar con ajustes sin guardar.")
    SetTimer(app.poller,0)
    app.settingsDirty := false,app.job := {action:"capture"}
    SmokeAssert(!app.CanUpdateNow(),"No actualizar durante una grabación.")
    ; Una transcripción en segundo plano no impide grabar ni abrir otra sesión.
    app.job := 0,app.task := {action:"transcribe",dir:app.data,pid:ProcessExist(),started:A_TickCount,cancelled:0,yielding:false,item:app.NewQueueItem("C:\demo\Junta con el cliente.m4a")}
    app.task.item.state := "active",app.task.item.percent := 42,app.task.item.detail := "Faltan unos 12 min",app.queueRunning := true
    app.queue := [app.NewQueueItem("C:\demo\Clase de historia.mp3"),app.NewQueueItem("C:\demo\Idea para el portal.m4a")]
    SmokeAssert(!app.Busy(),"Pasar a texto no debe bloquear una grabación.")
    SmokeAssert(!app.CanUpdateNow(),"No actualizar mientras se pasa a texto.")
    SmokeAssert(app.QueueTotal() = 3 && IsObject(app.QueuedItem("","C:\demo\Clase de historia.mp3")),"La fila debe contar sus audios.")
    app.RefreshHome(),app.UpdateMic(),SmokeAssert(app.strip.Visible && !app.steps.Visible,"Falta el avance en el panel.")
    app.ShowQueue(),SmokeImage(app,app.main,"panel-fila"),SmokeImage(app,app.queueWindow,"fila"),app.queueWindow.Hide()
    app.RemoveQueueItem(app.queue[1]),SmokeAssert(app.queue.Length = 1,"Debe poder quitarse un audio de la fila.")
    app.task := 0,app.queueRunning := false,app.queue := [],app.RefreshHome()
    SmokeAssert(!app.strip.Visible && app.steps.Visible,"El panel debe volver a la normalidad.")
    app.ShowResources()
    for level in ["low","high","normal"]
        app.ChoosePower(level),SmokeAssert(IniRead(app.config,"ajustes","power","") = level,"No se guardó el nivel de recursos.")
    app.ChoosePower("high"),SmokeImage(app,app.resourcesWindow,"recursos"),app.CloseResources()
    SetTimer(app.poller,400)
    app.OpenUpdates(),app.updateWindow.Hide()
    SmokeAssert(!app.ApplyUpdate(),"No instalar sin una actualización descargada.")
    app.Plegar(),app.ShowMain(true),app.ShowSessions(),SmokeWait(app)
    ; Imágenes sólo de ventanas propias y con los datos ficticios anteriores.
    for pair in [[app.main,"panel"],[app.sessionsWindow,"historial"],[app.recordingWindow,"grabacion"],[app.updateWindow,"actualizaciones"]] {
        SmokeImage(app,pair[1],pair[2])
    }
    FileAppend("OK: inicio, historial, búsqueda, nombre, eliminación de audio, restauración, editor, carpetas, teclas a la vista, ajustes, plegado, opciones de reunión, fila en segundo plano, recursos y actualización sin interrumpir tareas.",app.data "\smoke-ok.txt","UTF-8")
    ExitApp(0)
}
