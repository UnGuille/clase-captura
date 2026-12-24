; Selector compacto de pantalla, fuentes de audio y dispositivos para reuniones.
    OpenRecording() {
        if IsObject(this.job) && this.job.action = "capture" {
            this.Detener()
            return
        }
        if this.Busy()
            return
        if IsObject(this.recordingWindow) {
            this.Reveal(this.recordingWindow)
            return
        }
        this.ShowMain()
        g := Gui("+AlwaysOnTop -MaximizeBox +Owner" this.main.Hwnd,"Grabar · Captura")
        this.recordingWindow := g,this.Dark(g)
        this.recordChosenRegion := this.cfg["region"]
        g.AddText("x20 y18 w440 h30","¿Qué quieres grabar?").SetFont("s16 bold")
        refresh := (*) => this.RefreshRecording()
        this.recordSystem := this.Switch(g,"La reunión","Todo lo que suena: Teams, Meet, Zoom, un video…","speaker",20,64,440,64,this.cfg["audio"] = "both" || this.cfg["audio"] = "system",refresh)
        this.recordMic := this.Switch(g,"Mi voz","Lo que dices por el micrófono","mic",20,136,440,64,this.cfg["audio"] = "both" || this.cfg["audio"] = "mic",refresh)
        this.recordScreen := this.Switch(g,"Mi pantalla","Guarda también un video; ocupa más espacio","screen",20,208,440,64,this.cfg["screen"],refresh)
        this.recordHint := g.AddText("x20 y286 w440 h40 cAAAAAA","")
        ; Lo de siempre funciona sin tocar nada; elegir aparatos queda a un clic.
        this.recordMore := this.Button(g,"Elegir micrófono, bocina o pantalla","down",20,330,440,32,(*) => this.ToggleRecordingOptions(),"0F0F0F")
        before := this.SettingsSnapshot(g)
        g.AddText("x20 y376 w440 h20 cAAAAAA","Micrófono")
        mic := this.DeviceOptions("microfonos")
        this.recordMicIds := mic.ids
        this.recordMicDevice := g.AddDropDownList("x20 y398 w440 Choose1",mic.names)
        g.AddText("x20 y436 w440 h20 cAAAAAA","Dónde escuchas la reunión (bocinas o audífonos)")
        speakers := this.DeviceOptions("salidas")
        this.recordSystemIds := speakers.ids
        this.recordSystemDevice := g.AddDropDownList("x20 y458 w440 Choose1",speakers.names)
        for i,id in mic.ids
            if id = this.cfg["mic_id"]
                this.recordMicDevice.Choose(i)
        for i,id in speakers.ids
            if id = this.cfg["system_id"]
                this.recordSystemDevice.Choose(i)
        screens := []
        Loop MonitorGetCount()
            screens.Push("Pantalla " A_Index)
        this.recordRegion := g.AddText("x20 y496 w440 h20 cAAAAAA",this.cfg["region"] = "" ? "Pantalla completa" : "Región: " this.cfg["region"])
        this.recordMonitor := g.AddDropDownList("x20 y520 w140 Choose1",screens)
        try this.recordMonitor.Choose(Min(Integer(this.cfg["monitor"]),screens.Length))
        region := this.Button(g,"Elegir una parte","region",170,517,150,32,(*) => this.ChooseRecordingRegion())
        full := this.Button(g,"Toda","full",330,517,130,32,(*) => (this.recordChosenRegion := "",this.recordRegion.Text := "Pantalla completa"))
        devices := this.Button(g,"Buscar aparatos recién conectados","refresh",20,560,440,32,(*) => this.FindRecordingDevices())
        this.recordRegionButtons := [region,full]
        this.recordOptions := [],this.recordOptionsShown := false
        for hwnd,control in g
            if !before.Has(hwnd)
                this.recordOptions.Push(control),control.Visible := false
        this.recordStart := this.Button(g,"Empezar a grabar","mic",20,376,440,44,(*) => this.ConfirmRecording(),"FF0033")
        this.recordMonitor.OnEvent("Change",(*) => (this.recordChosenRegion := "",this.recordRegion.Text := "Pantalla completa"))
        g.OnEvent("Close",(*) => g.Hide()),g.OnEvent("Escape",(*) => g.Hide())
        this.ThemeControls(g),this.Reveal(g,"w480 h440")
        this.RefreshRecording()
    }

    ToggleRecordingOptions() {
        this.recordOptionsShown := !this.recordOptionsShown
        for control in this.recordOptions
            control.Visible := this.recordOptionsShown
        this.recordStart.Move(20,this.recordOptionsShown ? 610 : 376)
        this.SetButton(this.recordMore,this.recordOptionsShown ? "Ocultar opciones" : "Elegir micrófono, bocina o pantalla",,this.recordOptionsShown ? "up" : "down")
        this.WindowRect(this.recordingWindow,&x,&y,&w,&h)
        this.Place(this.recordingWindow,x,y,480,this.recordOptionsShown ? 674 : 440)
    }

    RefreshRecording() {
        this.recordMicDevice.Enabled := this.recordMic.Value
        this.recordSystemDevice.Enabled := this.recordSystem.Value
        this.recordMonitor.Enabled := this.recordScreen.Value
        for control in this.recordRegionButtons
            this.Enable(control,this.recordScreen.Value)
        sound := this.recordSystem.Value || this.recordMic.Value
        this.Enable(this.recordStart,sound || this.recordScreen.Value)
        this.recordHint.Text := sound ? (this.recordMic.Value ? "Tu voz se graba aunque te silencies en la llamada. Avisa a los demás que estás grabando." : "Avisa a los demás que estás grabando.")
            : this.recordScreen.Value ? "Será un video sin sonido: no se podrá pasar a texto." : "Enciende al menos una opción para empezar."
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
