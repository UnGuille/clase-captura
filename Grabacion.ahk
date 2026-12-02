; Selector compacto de pantalla, fuentes de audio y dispositivos para reuniones.
    OpenRecording() {
        if IsObject(this.job) && this.job.action = "capture" {
            this.Detener()
            return
        }
        if this.Busy()
            return
        if IsObject(this.recordingWindow) {
            this.recordingWindow.Show()
            return
        }
        this.ShowMain()
        g := Gui("+AlwaysOnTop +Resize +MinSize480x618 +Owner" this.main.Hwnd,"Grabar una reunión · Captura")
        this.recordingWindow := g,this.Dark(g)
        this.recordChosenRegion := this.cfg["region"]
        heading := g.AddText("x20 y18 w480 h30","¿Qué quieres grabar?")
        heading.SetFont("s16 bold")
        this.recordScreen := g.AddCheckbox("x20 y72 w480 h28 Checked" this.cfg["screen"],"Pantalla y audio (se guarda como video MP4)")
        description := g.AddText("x20 y108 w480 h40 cAAAAAA","Deja Pantalla desactivada para guardar sólo audio. Funciona con el sonido de Teams, Google Meet, Zoom y otras aplicaciones.")
        this.recordSystem := g.AddCheckbox("x20 y162 w480 h28 Checked" (this.cfg["audio"] = "both" || this.cfg["audio"] = "system"),"Sonido de la reunión / del equipo")
        this.recordMic := g.AddCheckbox("x20 y200 w480 h28 Checked" (this.cfg["audio"] = "both" || this.cfg["audio"] = "mic"),"Incluir mi micrófono")
        micLabel := g.AddText("x20 y248 w480 h22","Micrófono")
        mic := this.DeviceOptions("microfonos")
        this.recordMicIds := mic.ids
        this.recordMicDevice := g.AddDropDownList("x20 y276 w480 Choose1",mic.names)
        speakerLabel := g.AddText("x20 y318 w480 h22","Salida donde escuchas la reunión")
        speakers := this.DeviceOptions("salidas")
        this.recordSystemIds := speakers.ids
        this.recordSystemDevice := g.AddDropDownList("x20 y346 w480 Choose1",speakers.names)
        for i,id in mic.ids
            if id = this.cfg["mic_id"]
                this.recordMicDevice.Choose(i)
        for i,id in speakers.ids
            if id = this.cfg["system_id"]
                this.recordSystemDevice.Choose(i)
        screens := []
        Loop MonitorGetCount()
            screens.Push("Pantalla " A_Index)
        this.recordMonitor := g.AddDropDownList("x20 y398 w190 Choose1",screens)
        try this.recordMonitor.Choose(Min(Integer(this.cfg["monitor"]),screens.Length))
        region := this.Button(g,"Elegir región","",224,394,138,32,(*) => this.ChooseRecordingRegion())
        full := this.Button(g,"Todo el monitor","",376,394,124,32,(*) => (this.recordChosenRegion := "",this.recordRegion.Text := "Pantalla completa"))
        this.recordRegion := g.AddText("x20 y438 w480 h22 cAAAAAA",this.cfg["region"] = "" ? "Pantalla completa" : "Región: " this.cfg["region"])
        this.recordHint := g.AddText("x20 y478 w480 h66 cAAAAAA","Elige la misma salida que usas en la reunión. Tu micrófono se grabará aunque esté silenciado en la llamada. Al terminar podrás transcribir el audio.")
        this.recordStart := this.Button(g,"Comenzar grabación","mic",20,558,306,40,(*) => this.ConfirmRecording(),"FF0033")
        devices := this.Button(g,"Buscar dispositivos","",340,558,160,40,(*) => this.FindRecordingDevices())
        this.recordScreen.OnEvent("Click",(*) => this.RefreshRecording())
        this.recordMic.OnEvent("Click",(*) => this.RefreshRecording())
        this.recordSystem.OnEvent("Click",(*) => this.RefreshRecording())
        this.recordMonitor.OnEvent("Change",(*) => (this.recordChosenRegion := "",this.recordRegion.Text := "Pantalla completa"))
        this.recordRegionButtons := [region,full]
        g.OnEvent("Size",(guiObj,mm,w,h) => (heading.Move(20,18,w-40,30),description.Move(20,108,w-40,40),this.recordScreen.Move(20,72,w-40,28),this.recordSystem.Move(20,162,w-40,28),this.recordMic.Move(20,200,w-40,28),micLabel.Move(20,248,w-40,22),speakerLabel.Move(20,318,w-40,22),this.recordMicDevice.Move(20,276,w-40),this.recordSystemDevice.Move(20,346,w-40),this.recordRegion.Move(20,438,w-40,22),this.recordHint.Move(20,478,w-40,Max(60,h-556)),this.MoveControl(this.recordStart,20,h-60,w-214,40),this.MoveControl(devices,w-180,h-60,160,40)))
        g.OnEvent("Size",(guiObj,mm,w,h) => (this.recordMonitor.Move(20,398,(w-60)/3),this.MoveControl(region,30+(w-60)/3,394,(w-60)/3,32),this.MoveControl(full,40+2*(w-60)/3,394,(w-60)/3,32)))
        g.OnEvent("Close",(*) => g.Hide()),g.OnEvent("Escape",(*) => g.Hide())
        this.ThemeControls(g),g.Show("w520 h618")
        this.RefreshRecording()
    }

    RefreshRecording() {
        this.recordMicDevice.Enabled := this.recordMic.Value
        this.recordSystemDevice.Enabled := this.recordSystem.Value
        this.recordMonitor.Enabled := this.recordScreen.Value
        for control in this.recordRegionButtons
            control.Enabled := this.recordScreen.Value
        this.recordStart.Enabled := this.recordScreen.Value || this.recordMic.Value || this.recordSystem.Value
        this.SetButton(this.recordStart,"Comenzar grabación",this.recordStart.Enabled ? "FF0033" : "272727")
        this.recordHint.Text := this.recordSystem.Value || this.recordMic.Value ? "Elige la misma salida que usas en la reunión. Tu micrófono se grabará aunque esté silenciado en la llamada. Al terminar podrás transcribir el audio." : "Se guardará video sin sonido. Activa el sonido del equipo o tu micrófono si quieres obtener una transcripción."
    }

    ReadRecordingChoices() {
        system := this.recordSystem.Value,mic := this.recordMic.Value
        return Map("screen",this.recordScreen.Value,"audio",system && mic ? "both" : system ? "system" : mic ? "mic" : "none",
            "mic_id",this.recordMicIds[this.recordMicDevice.Value],"system_id",this.recordSystemIds[this.recordSystemDevice.Value],"monitor",this.recordMonitor.Value,"region",this.recordChosenRegion)
    }

    ConfirmRecording() {
        if this.Busy()
            return
        choices := this.ReadRecordingChoices()
        if !choices["screen"] && choices["audio"] = "none"
            return
        if this.settingsDirty && !this.SaveSettings()
            return
        for key,value in choices
            this.cfg[key] := value
        this.Persist()
        if IsObject(this.settings) {
            this.fields["screen"].Value := this.cfg["screen"]
            this.fields["audio"].Choose(Map("both",1,"system",2,"mic",3,"none",4)[this.cfg["audio"]])
            this.fields["monitor"].Choose(this.cfg["monitor"])
            this.UpdateDetectedDevices()
            this.settingsDirty := false
        }
        this.recordingWindow.Hide()
        this.Grabar()
    }

    FindRecordingDevices() {
        if this.StartJob("inspect")
            this.recordHint.Text := "Buscando dispositivos… Al terminar se actualizarán estas listas."
    }

    RefreshRecordingDevices() {
        if !IsObject(this.recordingWindow)
            return
        for pair in [["microfonos",this.recordMicDevice,"recordMicIds"],["salidas",this.recordSystemDevice,"recordSystemIds"]] {
            options := this.DeviceOptions(pair[1])
            control := pair[2],idsField := pair[3]
            previousIds := this.%idsField%
            selected := previousIds[control.Value]
            control.Delete(),control.Add(options.names),control.Choose(1)
            this.%idsField% := options.ids
            for i,id in options.ids
                if id = selected
                    control.Choose(i)
        }
        this.recordHint.Text := "Dispositivos encontrados. Elige la salida de tu reunión y, si quieres incluirte, tu micrófono."
    }

    ChooseRecordingRegion() {
        selected := this.SelectCaptureRegion(this.recordingWindow)
        if selected != ""
            this.recordChosenRegion := selected,this.recordRegion.Text := "Región: " selected
    }
