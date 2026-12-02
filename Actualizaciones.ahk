; Métodos de ClaseCaptura: actualización en segundo plano, sólo con la app libre.
    InitUpdates() {
        this.updateJob := 0,this.updateWindow := 0,this.updateReady := "",this.updateApplying := false
        this.updateDevelopment := false,probe := A_ScriptDir
        Loop {
            if FileExist(probe "\.git") {
                this.updateDevelopment := true
                break
            }
            SplitPath(probe,,&parent)
            if parent = "" || parent = probe
                break
            probe := parent
        }
        this.updateMessage := "Las actualizaciones se buscan automáticamente una vez al día."
        this.appVersion := Trim(FileRead(A_ScriptDir "\VERSION","UTF-8"))
        this.updateTimer := ObjBindMethod(this,"CheckUpdates")
        if !this.updateDevelopment && EnvGet("CLASE_CAPTURA_DISABLE_UPDATES") != "1" {
            if EnvGet("CLASE_CAPTURA_SKIP_UPDATE_ONCE") != "1"
                SetTimer(this.updateTimer,-10000)
            SetTimer(ObjBindMethod(this,"CheckUpdates"),3600000)
        }
        last := IniRead(this.config,"actualizaciones","ultima_carpeta","")
        if last != "" {
            state := IniRead(last "\estado.ini","estado","state","")
            if state = "ready" && FileExist(last "\pendiente.json") && IniRead(last "\estado.ini","estado","target","") = A_ScriptDir
                this.updateReady := last
            if state = "installed" || state = "error"
                this.updateMessage := IniRead(last "\estado.ini","estado","message",this.updateMessage)
        }
    }

    OpenUpdates() {
        this.ShowMain()
        if IsObject(this.updateWindow) {
            this.updateWindow.Show(),this.UpdateUpdateWindow()
            return
        }
        g := Gui("+AlwaysOnTop +Resize +MinSize460x360 +Owner" this.main.Hwnd,"Actualizaciones · Captura")
        this.updateWindow := g,this.Dark(g)
        heading := g.AddText("x20 y20 w500 h30","Captura " this.appVersion)
        heading.SetFont("s16 bold")
        this.updateAuto := g.AddCheckbox("x20 y78 w500 h28 Checked" this.cfg["auto_update"],"Actualizar automáticamente cuando la app esté libre")
        this.updateAuto.Enabled := !this.updateDevelopment
        this.updateAuto.OnEvent("Click",(*) => (this.cfg["auto_update"] := this.updateAuto.Value,this.Persist()))
        info := g.AddText("x20 y122 w500 h80 cAAAAAA",this.updateDevelopment ? "Esta copia se administra con Git. Instala la edición para Windows para recibir actualizaciones automáticas sin tocar tu código." : "Buscamos versiones estables una vez al día. Se instalan al plegar Captura, sin grabaciones, tareas ni cambios pendientes. Tus sesiones, modelos y preferencias se conservan.")
        this.updateStatus := g.AddText("x20 y220 w500 h54",this.updateMessage)
        this.updateCheckBtn := this.Button(g,"Buscar ahora","",20,296,190,38,(*) => this.CheckUpdates(true))
        this.updateApplyBtn := this.Button(g,"Instalar y reiniciar","",224,296,296,38,(*) => this.ApplyUpdate(true),"FF0033")
        downloads := this.Button(g,"Abrir descargas","",20,352,180,28,(*) => Run("https://github.com/UnGuille/clase-captura/releases/latest"),"0F0F0F")
        g.OnEvent("Size",(guiObj,mm,w,h) => (heading.Move(20,20,w-40,30),this.updateAuto.Move(20,78,w-40,28),info.Move(20,122,w-40,80),this.updateStatus.Move(20,220,w-40,Max(40,h-346)),this.MoveControl(this.updateCheckBtn,20,h-98,190,38),this.MoveControl(this.updateApplyBtn,224,h-98,w-244,38),this.MoveControl(downloads,20,h-42,180,28)))
        g.OnEvent("Close",(*) => g.Hide()),g.OnEvent("Escape",(*) => g.Hide())
        this.ThemeControls(g),g.Show("w540 h396")
        this.UpdateUpdateWindow()
    }

    UpdateUpdateWindow() {
        if !IsObject(this.updateWindow)
            return
        this.updateStatus.Text := this.updateMessage
        this.updateCheckBtn.Enabled := !IsObject(this.updateJob) && !this.updateDevelopment
        this.updateApplyBtn.Enabled := this.updateReady != "" && !IsObject(this.updateJob) && !this.updateDevelopment
        this.SetButton(this.updateApplyBtn,"Instalar y reiniciar",this.updateApplyBtn.Enabled ? "FF0033" : "272727")
    }

    CheckUpdates(manual := false) {
        if EnvGet("CLASE_CAPTURA_DISABLE_UPDATES") = "1" || this.updateApplying || IsObject(this.updateJob)
            return
        if this.updateDevelopment {
            if manual
                this.updateMessage := "La copia de Git conserva tu código. Usa la edición instalada para actualizar automáticamente.",this.UpdateUpdateWindow()
            return
        }
        if !manual && this.cfg["auto_update"] != "1"
            return
        last := IniRead(this.config,"actualizaciones","ultima_busqueda","")
        if !manual && last != "" {
            try if DateDiff(A_Now,last,"Hours") < 24
                return
        }
        try {
            dir := this.data "\actualizaciones\" FormatTime(,"yyyyMMdd-HHmmss") "-" A_TickCount
            DirCreate(dir)
            command := '"' A_WinDir '\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "' A_ScriptDir '\Actualizar.ps1" -Action Check -AppDir "' A_ScriptDir '" -EstadoDir "' dir '"'
            Run(command,A_ScriptDir,"Hide",&pid)
            this.updateJob := {pid:pid,dir:dir,manual:manual}
            this.updateMessage := "Buscando una versión nueva…"
            IniWrite(A_Now,this.config,"actualizaciones","ultima_busqueda")
            IniWrite(dir,this.config,"actualizaciones","ultima_carpeta")
            this.UpdateUpdateWindow()
        } catch as err {
            this.updateMessage := "No se pudo comprobar la versión. Puedes seguir utilizando Captura. " err.Message
            this.UpdateUpdateWindow()
        }
    }

    PollUpdates() {
        if IsObject(this.updateJob) {
            task := this.updateJob,path := task.dir "\estado.ini"
            this.updateMessage := IniRead(path,"estado","message",this.updateMessage)
            if !ProcessExist(task.pid) {
                state := IniRead(path,"estado","state","error")
                this.updateJob := 0
                if state = "deferred"
                    IniWrite(DateAdd(A_Now,-23,"Hours"),this.config,"actualizaciones","ultima_busqueda")
                if state = "ready"
                    this.updateReady := task.dir
                else if state != "error"
                    this.updateReady := ""
                this.UpdateUpdateWindow()
            } else if IsObject(this.updateWindow)
                this.updateStatus.Text := this.updateMessage
        }
        if this.cfg["auto_update"] = "1" && this.updateReady != "" && this.folded && A_TimeIdlePhysical >= 8000 && this.CanUpdateNow()
            this.ApplyUpdate()
    }

    CanUpdateNow() {
        return !this.updateApplying && !IsObject(this.updateJob) && !this.starting && !IsObject(this.job) && !IsObject(this.setupJob) && !IsObject(this.historyTask)
            && !this.dirty && !this.settingsDirty && this.pendingFiles.Length = 0 && !this.updateDevelopment
    }

    ApplyUpdate(manual := false) {
        Critical()
        if this.updateReady = "" || !this.CanUpdateNow() {
            Critical("Off")
            if manual
                this.updateMessage := "Guarda las ediciones y termina las tareas y la cola antes de instalar.",this.UpdateUpdateWindow()
            return false
        }
        this.updateApplying := true
        Critical("Off")
        try {
            dir := this.updateReady
            parentId := DllCall("GetCurrentProcessId","uint")
            command := '"' A_WinDir '\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "' A_ScriptDir '\Actualizar.ps1" -Action Apply -AppDir "' A_ScriptDir '" -EstadoDir "' dir '" -PendingFile "' dir '\pendiente.json" -ParentId ' parentId
            Run(command,A_ScriptDir,"Hide")
            ExitApp()
        } catch as err {
            this.updateApplying := false,this.updateReady := "",this.updateMessage := "No se pudo iniciar la instalación. " err.Message
            IniWrite("",this.config,"actualizaciones","ultima_carpeta")
            this.UpdateUpdateWindow()
            return false
        }
    }
