; Métodos de ClaseCaptura. Incluido dentro de su clase para compartir el tema visual.
    ShowSessions() {
        if IsObject(this.sessionsWindow) {
            this.Reveal(this.sessionsWindow)
            this.StartHistory()
            return
        }
        g := Gui("+AlwaysOnTop +Resize +MinSize560x420 +Owner" this.main.Hwnd,"Historial · Captura")
        this.sessionsWindow := g, this.Dark(g)
        title := g.AddText("x16 y16 w270 h28","Tus sesiones")
        title.SetFont("s14 bold")
        this.historyRefreshBtn := this.Button(g,"Actualizar","refresh",390,14,100,32,(*) => this.StartHistory())
        this.historyAddBtn := this.Button(g,"Agregar","folder",500,14,144,32,(*) => this.HistoryAddFolder())
        this.historySearch := g.AddEdit("x16 y60 w414 h32 -E0x200 Background272727 cF1F1F1")
        SendMessage(0x1501,1,StrPtr("Buscar por nombre o fecha"),this.historySearch)
        this.historyFilter := g.AddDropDownList("x442 y60 w202 Choose1",["Todas","Con texto","Sólo audio","Papelera"])
        this.historySearch.OnEvent("Change",(*) => this.FilterHistory())
        this.historyFilter.OnEvent("Change",(*) => this.FilterHistory())
        this.historyList := g.AddListView("x16 y108 w628 h264 -Hdr -Multi -Border -E0x200 Background181818 cF1F1F1",["Nombre","Fecha","Contenido"])
        this.historyList.OnEvent("DoubleClick",(ctrl,row) => row > 0 ? this.HistoryOpen() : 0)
        this.historyList.OnEvent("ItemSelect",(*) => this.HistorySelection())
        this.historyStatus := g.AddText("x16 y382 w628 h44 cAAAAAA","Buscando grabaciones y transcripciones…")
        this.historyOpenBtn := this.Button(g,"Abrir","book",16,438,150,36,(*) => this.HistoryOpen(),"FF0033")
        this.historyRenameBtn := this.Button(g,"Renombrar","rename",176,438,150,36,(*) => this.HistoryRename())
        this.historyDeleteBtn := this.Button(g,"Eliminar…","trash",336,438,150,36,(*) => this.HistoryDelete())
        this.historyFilesBtn := this.Button(g,"Carpeta","folder",496,438,148,36,(*) => this.HistoryFiles())
        g.OnEvent("Size",(guiObj,mm,w,h) => this.ResizeHistory(mm,w,h))
        g.OnEvent("Close",(*) => g.Hide()),g.OnEvent("Escape",(*) => g.Hide())
        this.ThemeControls(g),this.Reveal(g,"w660 h490")
        this.FilterHistory(),this.StartHistory()
    }

    ResizeHistory(mm,w,h) {
        if mm = -1
            return
        this.MoveControl(this.historyRefreshBtn,w-278,14,124,32)
        this.MoveControl(this.historyAddBtn,w-144,14,128,32)
        this.historySearch.Move(16,60,w-246,32),this.historyFilter.Move(w-218,60,202)
        this.historyList.Move(16,108,w-32,h-226)
        this.historyList.ModifyCol(1,Max(140,w-322)),this.historyList.ModifyCol(2,140),this.historyList.ModifyCol(3,130)
        this.historyStatus.Move(16,h-108,w-32,44)
        width := (w-62)/4
        for i,btn in [this.historyOpenBtn,this.historyRenameBtn,this.historyDeleteBtn,this.historyFilesBtn]
            this.MoveControl(btn,16+(i-1)*(width+10),h-52,width,36)
        DllCall("RedrawWindow","ptr",this.sessionsWindow.Hwnd,"ptr",0,"ptr",0,"uint",0x85)
    }

    HistoryAddFolder() {
        this.sessionsWindow.Opt("+OwnDialogs")
        folder := DirSelect(,"3","Busca sesiones de Captura en otra carpeta")
        if folder != ""
            this.StartHistory("list","","",folder)
    }

    StartHistory(action := "list",path := "",title := "",extra := "") {
        if IsObject(this.historyTask)
            return false
        if action != "list" && this.Busy()
            return false
        if action != "list" && this.queueRunning && IsObject(this.QueuedItem(path)) {
            this.historyStatus.Text := "Esta sesión se está pasando a texto. Podrás cambiarla al terminar."
            return false
        }
        if !FileExist(this.python) {
            this.pendingAction := "history",this.ShowPreparation()
            return false
        }
        try {
            dir := this.data "\historial-trabajos\" FormatTime(,"yyyyMMdd-HHmmss") "-" A_TickCount
            DirCreate(dir),FileOpen(dir "\latido","w").Close()
            request := dir "\peticion.ini"
            FileOpen(request,"w","UTF-16").Close()
            for key,value in Map("action",action,"project",path,"title",title,"output",this.cfg["output"],"config",this.config,"extra_root",extra)
                IniWrite(value,request,"historial",key)
            Run('"' this.python '" "' A_ScriptDir '\historial.py" "' request '" --data "' this.data '"',A_ScriptDir,"Hide",&pid)
            this.historyTask := {dir:dir,pid:pid,action:action,path:path,started:A_TickCount}
            this.historyStatus.Text := action = "list" ? "Buscando todas tus sesiones…" : "Guardando el cambio…"
            this.HistorySelection()
            return true
        } catch as err {
            this.historyStatus.Text := "No se pudo iniciar el historial. " err.Message
            return false
        }
    }

    PollHistory() {
        if !IsObject(this.historyTask)
            return
        task := this.historyTask
        try FileOpen(task.dir "\latido","w").Close()
        if ProcessExist(task.pid)
            return
        this.historyTask := 0
        state := IniRead(task.dir "\estado.ini","estado","state","error")
        message := IniRead(task.dir "\estado.ini","estado","message","No se pudo leer el historial. Pulsa Actualizar para reintentar.")
        if state = "done" {
            this.historyRows := []
            for line in StrSplit(FileRead(task.dir "\sesiones.tsv","UTF-8"),"`n","`r") {
                fields := StrSplit(line,"`t")
                if fields.Length = 9
                    this.historyRows.Push({path:fields[1],title:fields[2],date:fields[3],state:fields[4],deleted:fields[6],kind:fields[8],audio:fields[9]="1"})
            }
            if task.path = this.project && task.action != "list" {
                if task.action = "trash" {
                    this.CloseReview(),this.project := "",this.source := ""
                } else if task.action = "trash_text"
                    this.CloseReview()
                else if task.action = "trash_audio"
                    this.source := ""
                IniWrite(this.project,this.config,"sesion","project"),IniWrite(this.source,this.config,"sesion","source")
            }
            if this.project != "" && FileExist(this.project "\audio.flac") && IniRead(this.project "\proyecto.ini","estado","audio_removed","0") != "1" {
                this.source := this.project "\audio.flac"
                IniWrite(this.source,this.config,"sesion","source")
            }
            this.UpdateSourceLabel()
            if task.action = "rename"
                this.historySearch.Value := ""
            this.FilterHistory()
        } else
            this.lastJobDir := task.dir,this.lastMessage := message
        this.historyStatus.Text := message
        this.HistorySelection()
    }

    HistoryCurrent() {
        row := this.historyList.GetNext()
        return row > 0 && row <= this.historyShown.Length ? this.historyShown[row] : 0
    }

    FilterHistory() {
        if !IsObject(this.sessionsWindow)
            return
        selected := this.HistoryCurrent(),path := IsObject(selected) ? selected.path : ""
        query := StrLower(Trim(this.historySearch.Value)),filter := this.historyFilter.Value
        this.historyLoading := true
        SendMessage(0xB,0,0,this.historyList)
        try {
            this.historyList.Delete(),this.historyShown := [],select := 0
            for item in this.historyRows {
                if (filter = 4) != (item.deleted != "")
                    continue
                if filter = 2 && item.state != "Texto listo"
                    continue
                if filter = 3 && item.state != "Audio guardado" && item.state != "Por recuperar"
                    continue
                if query != "" && !InStr(StrLower(item.title " " item.date),query)
                    continue
                detail := item.deleted != "" ? (item.kind = "text" ? "Texto eliminado" : item.kind = "audio" ? "Audio eliminado" : "Sesión eliminada") : item.state
                this.historyList.Add(,item.title,SubStr(item.date,1,16),detail)
                this.historyShown.Push(item)
                if item.path = path
                    select := this.historyShown.Length
            }
            if this.historyShown.Length
                this.historyList.Modify(select ? select : 1,"Select Focus Vis")
        } finally {
            SendMessage(0xB,1,0,this.historyList)
            DllCall("RedrawWindow","ptr",this.historyList.Hwnd,"ptr",0,"ptr",0,"uint",0x85)
            this.historyLoading := false
        }
        this.historyStatus.Text := this.historyShown.Length " resultados · " (filter = 4 ? "Selecciona un elemento para restaurarlo." : "Doble clic para abrir. El texto y el audio se eliminan por separado.")
        this.HistorySelection()
    }

    HistorySelection() {
        if this.historyLoading || !IsObject(this.sessionsWindow)
            return
        item := this.HistoryCurrent(),trash := this.historyFilter.Value = 4,ready := IsObject(item) && !IsObject(this.historyTask)
        this.Enable(this.historyOpenBtn,ready),this.Enable(this.historyFilesBtn,ready)
        this.Enable(this.historyRenameBtn,ready && !trash),this.Enable(this.historyDeleteBtn,ready && !trash)
        this.historyRenameBtn.Visible := !trash,this.historyDeleteBtn.Visible := !trash
        this.SetButton(this.historyOpenBtn,trash ? "Restaurar" : "Abrir",,trash ? "restore" : "book")
        this.Enable(this.historyRefreshBtn,!IsObject(this.historyTask))
    }

    HistoryOpen() {
        item := this.HistoryCurrent()
        if !IsObject(item) || IsObject(this.historyTask)
            return
        if item.deleted != "" {
            this.StartHistory("restore",item.path)
            return
        }
        if this.LoadSession(item.path) && FileExist(item.path "\segmentos.tsv")
            this.Revisar()
    }

    HistoryFiles() {
        item := this.HistoryCurrent()
        if IsObject(item)
            Run('explorer.exe "' item.path '"')
    }

    HistoryRename() {
        item := this.HistoryCurrent()
        if !IsObject(item) || this.Busy()
            return
        this.sessionsWindow.Opt("+OwnDialogs")
        answer := InputBox("El nombre cambia sólo en Captura; el archivo original conserva su nombre.","Renombrar sesión","w420 h145",item.title)
        if answer.Result = "OK"
            this.StartHistory("rename",item.path,answer.Value)
    }

    HistoryDelete() {
        item := this.HistoryCurrent()
        if !IsObject(item) || item.deleted != "" || this.Busy()
            return
        if IsObject(this.historyDeleteWnd) {
            this.Reveal(this.historyDeleteWnd)
            return
        }
        g := Gui("+AlwaysOnTop +Owner" this.sessionsWindow.Hwnd,"Eliminar · Captura")
        this.historyDeleteWnd := g,this.Dark(g)
        heading := g.AddText("x20 y18 w420 h30","¿Qué quieres eliminar?")
        heading.SetFont("s14 bold")
        g.AddText("x20 y58 w420 h44 cAAAAAA",item.title)
        text := g.AddRadio("x20 y114 w420 h30 Checked","Sólo la transcripción y sus notas")
        audio := g.AddRadio("x20 y154 w420 h30","Sólo el audio y las grabaciones de la sesión")
        all := g.AddRadio("x20 y194 w420 h30","La sesión completa")
        audio.Enabled := item.audio
        text.Enabled := item.state = "Texto listo"
        if !text.Enabled {
            text.Value := 0
            if item.audio
                audio.Value := 1
            else
                all.Value := 1
        }
        g.AddText("x20 y240 w420 h76 cAAAAAA","Se enviará a la Papelera de Captura y podrás restaurarlo. Los archivos originales que importaste desde otra carpeta se conservan. Los archivos de la papelera siguen ocupando espacio.")
        this.Button(g,"Enviar a la papelera","trash",20,330,250,38,(*) => this.ConfirmHistoryDelete(item,text.Value ? "trash_text" : audio.Value ? "trash_audio" : "trash"),"FF0033")
        this.Button(g,"Cancelar","",284,330,156,38,(*) => this.CloseHistoryDelete())
        g.OnEvent("Close",(*) => this.CloseHistoryDelete()),g.OnEvent("Escape",(*) => this.CloseHistoryDelete())
        this.ThemeControls(g),this.Reveal(g,"w460 h388")
    }

    ConfirmHistoryDelete(item,action) {
        if this.Busy()
            return
        if item.path = this.project && (action = "trash" || action = "trash_text") && !this.CanLeaveReview()
            return
        this.CloseHistoryDelete()
        this.StartHistory(action,item.path)
    }

    CloseHistoryDelete() {
        if IsObject(this.historyDeleteWnd)
            this.DestroyGui(this.historyDeleteWnd)
        this.historyDeleteWnd := 0
    }
