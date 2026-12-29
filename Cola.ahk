; Pasar a texto en segundo plano: una fila propia, para poder grabar o abrir otra sesión mientras tanto.
    InitQueue() {
        this.task := 0,this.queue := [],this.queueDone := [],this.queueRunning := false
        this.queueWindow := 0,this.queueRows := [],this.stripKey := "",this.liveCompact := false
        this.queueSaved := "",this.queueNotice := false,this.queueHeight := 0
        this.stripView := {title:"",detail:"",percent:-1,state:"waiting"}
    }

    NewQueueItem(source,project := "") {
        title := project != "" ? IniRead(project "\proyecto.ini","estado","title","") : ""
        if title = ""
            SplitPath(source,&title)
        return {source:source,project:project,title:title,state:"waiting",percent:-1,detail:"",message:"",code:"",dir:""}
    }

    ; Lo pendiente sobrevive a un cierre o a un apagón: al abrir de nuevo se ofrece continuar.
    SaveQueue() {
        items := IsObject(this.task) ? [this.task.item] : []
        items.Push(this.queue*)
        key := ""
        for item in items
            key .= item.project "|" item.source "`n"
        if key = this.queueSaved
            return
        this.queueSaved := key
        try {
            try IniDelete(this.config,"fila")
            IniWrite(items.Length,this.config,"fila","count")
            for i,item in items
                IniWrite(item.project,this.config,"fila","project" i),IniWrite(item.source,this.config,"fila","source" i)
        }
    }

    RestoreQueue() {
        Loop Integer(IniRead(this.config,"fila","count","0")) {
            project := IniRead(this.config,"fila","project" A_Index,""),source := IniRead(this.config,"fila","source" A_Index,"")
            if project != "" && (!FileExist(project "\proyecto.ini") || FileExist(project "\transcripcion.json"))
                continue
            if FileExist(source)
                this.queue.Push(this.NewQueueItem(source,project))
        }
        this.RefreshHome()
    }

    AddToQueue() {
        files := this.ChooseMedia()
        if files is Array && files.Length
            this.QueueFiles(files)
    }

    QueueFiles(files) {
        added := 0
        for path in files
            if FileExist(path) && !InStr(FileExist(path),"D") && !IsObject(this.QueuedItem("",path))
                this.queue.Push(this.NewQueueItem(path)),added += 1
        this.StartQueue()
        this.Flash(!added ? "Ese audio ya está en la fila." : added = 1 ? "Agregado a la fila." : added " audios agregados a la fila.")
    }

    ; La sesión indicada, si está pasando a texto o espera su turno.
    QueuedItem(project,source := "") {
        items := IsObject(this.task) ? [this.task.item] : []
        items.Push(this.queue*)
        for item in items {
            if project != "" && item.project = project
                return item
            if source != "" && item.source = source && (project = "" || item.project = "")
                return item
        }
        return 0
    }

    QueueTotal() {
        return this.queueDone.Length+(IsObject(this.task) ? 1 : 0)+this.queue.Length
    }

    ; Un aviso breve junto al cursor.
    Flash(text) {
        ToolTip(text),SetTimer(() => ToolTip(),-2600)
    }

    Transcribir() {
        if this.updateApplying || (IsObject(this.job) && this.job.action != "capture")
            return
        done := this.project != "" && FileExist(this.project "\transcripcion.json")
        if this.source != "" && !done && !this.QueuedItem(this.project,this.source) && !IsObject(this.job) {
            item := this.NewQueueItem(this.source,this.project)
            if this.queueRunning
                this.queue.Push(item)
            else
                this.queue.InsertAt(1,item)
        }
        if !this.queue.Length {
            if IsObject(this.task)
                this.ShowQueue()
            else if this.source = ""
                this.Importar()
            else
                this.Flash("Ya existe una transcripción. Usa Leer el texto; vuelve a abrir el archivo si quieres otra versión.")
            return
        }
        this.StartQueue()
    }

    StartQueue() {
        if !this.queueRunning {
            if !this.Ready("transcribe")
                return
            if this.pc.weak && IniRead(this.config,"interfaz","recursos_v1","0") != "1" {
                this.ShowResources(() => this.StartQueue())
                return
            }
            this.queueDone := [],this.queueNotice := false
        }
        this.homeError := false,this.queueRunning := true
        this.PumpQueue(),this.RefreshHome()
    }

    PumpQueue() {
        if !this.queueRunning || IsObject(this.task) || this.updateApplying
            return
        if !this.queue.Length {
            this.queueRunning := false
            return
        }
        ; Esperar a que termine una comprobación o un cambio del historial; se intenta de nuevo en cada ciclo.
        if (IsObject(this.setupJob) && this.setupJob.mode != "notes") || (IsObject(this.historyTask) && this.historyTask.action != "list")
            return
        if !(this.coreReady && this.modelReady && FileExist(this.python)) {
            if IsObject(this.job) && this.job.action = "capture"
                return
            this.queueRunning := false,this.Ready("transcribe")
            return
        }
        item := this.queue.RemoveAt(1)
        try {
            this.task := this.LaunchEngine("transcribe",item.project,item.source)
            this.task.item := item,this.task.yielding := false
            item.state := "active",item.percent := -1,item.detail := "Preparando…",item.dir := this.task.dir
        } catch as err {
            this.task := 0,item.state := "error",item.message := "No se pudo iniciar: " err.Message
            this.queueDone.InsertAt(1,item)
        }
    }

    PollTask() {
        if !IsObject(this.task) {
            this.PumpQueue()
            return
        }
        task := this.task,item := task.item,path := task.dir "\estado.ini"
        ; La grabación tiene preferencia: mientras dura, el motor baja la prioridad de la transcripción.
        recording := IsObject(this.job) && this.job.action = "capture"
        if recording != task.yielding {
            try {
                if recording
                    FileOpen(task.dir "\ceder","w").Close()
                else
                    FileDelete(task.dir "\ceder")
                task.yielding := recording
            }
        }
        percent := IniRead(path,"estado","progress","-1"),eta := IniRead(path,"estado","eta","-1")
        item.percent := IsNumber(percent) ? Integer(Max(-1,Min(100,Number(percent)))) : -1
        item.detail := task.cancelled ? "Deteniendo…" : item.percent < 0 ? "Leyendo el audio…"
            : recording ? "Con calma mientras grabas" : this.EtaText(IsInteger(eta) ? Integer(eta) : -1,0)
        project := IniRead(path,"estado","project","")
        if project != "" && item.project = "" {
            mine := this.project = "" && this.source = item.source
            item.project := project,this.FileNewSession(project)
            if mine
                this.project := project,IniWrite(project,this.config,"sesion","project"),IniWrite("",this.config,"sesion","source")
        }
        ; Lo avanzado queda en bloques.jsonl: cerrar un motor que no responde no pierde nada.
        if task.cancelled && A_TickCount-task.cancelled > 20000 && ProcessExist(task.pid)
            ProcessClose(task.pid)
        if !ProcessExist(task.pid)
            this.FinishTask()
        else
            this.UpdateStrip(),this.UpdateQueueWindow()
    }

    FinishTask() {
        task := this.task,item := task.item,path := task.dir "\estado.ini"
        status := IniRead(path,"estado","state",""),message := IniRead(path,"estado","message","")
        project := IniRead(path,"estado","project",""),source := IniRead(path,"estado","source","")
        warning := IniRead(path,"estado","warning",""),item.code := IniRead(path,"estado","code","")
        if status != "done" && status != "error" && status != "cancelled"
            message := task.cancelled ? "Transcripción detenida." : this.CrashNote(task),status := task.cancelled ? "cancelled" : "error"
        mine := this.QueuedItem(this.project,this.source) = item
        this.task := 0
        if project != ""
            item.project := project
        if source != "" && FileExist(source)
            item.source := source
        item.detail := "",item.state := status,item.message := message (warning != "" ? "`n" warning : "")
        if item.code = "model_missing" {
            ; Vuelve al frente: al preparar la voz continúa solo.
            item.state := "waiting",this.queue.InsertAt(1,item),this.queueRunning := false
            this.SetModelHelp(true)
        } else
            this.queueDone.InsertAt(1,item)
        if status != "cancelled" && !mine
            this.queueNotice := true
        if status = "done"
            this.RememberProject(item.project)
        if mine {
            this.project := item.project,this.source := item.source
            IniWrite(this.project,this.config,"sesion","project"),IniWrite(this.source,this.config,"sesion","source")
            this.UpdateSourceLabel()
        }
        if status = "error" && (mine || item.code = "model_missing") && !IsObject(this.job)
            this.ShowTaskError(item)
        else if !IsObject(this.job)
            this.Tell(item.message)
        last := !this.queue.Length
        this.PumpQueue()
        if status = "error"
            TrayTip("No se pudo pasar a texto «" item.title "». Abre Captura para elegir cómo continuar.","Captura",3)
        else if status = "done" && last {
            if mine && !this.folded && !IsObject(this.job) && !this.OtherWindowOpen()
                this.CloseReview(),this.Revisar()
            else {
                ready := 0
                for done in this.queueDone
                    ready += done.state = "done"
                TrayTip(ready > 1 ? "Listo: " ready " audios ya son texto." : "«" item.title "» ya es texto.","Captura",1)
            }
        }
        this.RefreshHome()
    }

    ; No abrir el texto encima de lo que la persona está usando.
    OtherWindowOpen() {
        for panel in [this.recordingWindow,this.settings,this.sessionsWindow,this.queueWindow,this.resourcesWindow,this.setupWindow,this.pickerWindow,this.styleWindow]
            if IsObject(panel) && DllCall("IsWindowVisible","ptr",panel.Hwnd)
                return true
        return IsObject(this.review) && (this.dirty || DllCall("IsWindowVisible","ptr",this.review.Hwnd))
    }

    ShowTaskError(item) {
        this.homeError := true,this.failureCode := item.code,this.lastAction := "transcribe",this.lastJobDir := item.dir
        this.Tell(item.message)
    }

    CrashNote(job) {
        note := FormatTime(,"yyyy-MM-dd HH:mm:ss") " [interfaz] El motor (pid " job.pid ") desapareció sin estado final durante «" job.action "».`n"
        try FileAppend(note,job.dir "\diagnostico.log","UTF-8")
        return "El motor se cerró sin confirmar el resultado. Abre Mis archivos para revisar los parciales.`nPara depurar: " job.dir "\diagnostico.log (y fallo-nativo.log)"
    }

    OpenQueueItem(item) {
        if item.state = "active" || item.state = "waiting"
            return
        if IsObject(this.job) {
            ; Grabando no se cambia de sesión, pero el documento sí se puede leer.
            if item.state = "done" && FileExist(item.project "\clase.docx")
                Run('"' item.project '\clase.docx"')
            else
                this.Flash("Podrás abrirlo al terminar la grabación.")
            return
        }
        this.queueWindow.Hide()
        if item.project != "" && FileExist(item.project "\proyecto.ini") {
            if !this.LoadSession(item.project)
                return
        } else if !this.Importar(item.source)
            return
        if item.state = "done"
            this.Revisar()
        else if item.state = "error"
            this.ShowTaskError(item)
    }

    RemoveQueueItem(item) {
        if item.state = "active" {
            if this.task.cancelled
                return
            FileOpen(this.task.dir "\cancelar","w").Close()
            this.task.cancelled := A_TickCount,item.detail := "Deteniendo…"
            this.Flash("Se detiene. Lo avanzado queda guardado en tus sesiones.")
        } else
            for list in [this.queue,this.queueDone]
                for i,other in list
                    if other = item {
                        list.RemoveAt(i)
                        break
                    }
        this.RefreshHome()
    }

    ShowQueue(*) {
        if this.folded
            this.ShowMain()
        ; Al ver la lista terminada, el aviso del panel ya cumplió.
        this.queueNotice := this.queueNotice && (IsObject(this.task) || this.queueRunning)
        if !IsObject(this.queueWindow) {
            g := Gui("+AlwaysOnTop -MaximizeBox +Owner" this.main.Hwnd,"Pasando a texto · Captura")
            this.queueWindow := g,this.Dark(g)
            this.queueTitle := g.AddText("x20 y18 w440 h30","Pasando a texto")
            this.queueTitle.SetFont("s16 bold")
            Loop 6 {
                slot := A_Index,y := 62+(slot-1)*66
                row := this.Button(g,"","",20,y,400,58,ObjBindMethod(this,"ClickQueueRow",slot),"181818","row")
                close := this.Button(g,"","close",428,y+13,32,32,ObjBindMethod(this,"CloseQueueRow",slot),"0F0F0F")
                this.queueRows.Push({row:row,close:close,item:0,key:""})
            }
            this.queueMore := g.AddText("x20 y62 w440 h24 cAAAAAA","")
            this.queuePower := this.Button(g,"Equilibrado","gauge",20,100,215,38,(*) => this.ShowResources())
            this.queueAdd := this.Button(g,"Agregar otro audio","folder",245,100,215,38,(*) => this.AddToQueue())
            this.buttons[this.queuePower.Hwnd].hint := "Cuánto puede usar de tu PC"
            g.OnEvent("Close",(*) => g.Hide()),g.OnEvent("Escape",(*) => g.Hide())
            g.OnEvent("DropFiles",(guiObj,ctrl,files,x,y) => this.QueueFiles(files))
        }
        this.UpdateQueueWindow(true),this.Reveal(this.queueWindow,"w480 h" this.queueHeight)
        this.RefreshHome()
    }

    ClickQueueRow(slot,*) {
        if IsObject(this.queueRows[slot].item)
            this.OpenQueueItem(this.queueRows[slot].item)
    }

    CloseQueueRow(slot,*) {
        if IsObject(this.queueRows[slot].item)
            this.RemoveQueueItem(this.queueRows[slot].item)
    }

    UpdateQueueWindow(force := false) {
        if !IsObject(this.queueWindow) || (!force && !DllCall("IsWindowVisible","ptr",this.queueWindow.Hwnd))
            return
        items := IsObject(this.task) ? [this.task.item] : []
        items.Push(this.queue*),items.Push(this.queueDone*)
        failed := 0
        for done in this.queueDone
            failed += done.state != "done"
        total := this.QueueTotal(),pending := total-this.queueDone.Length
        title := !total ? "No hay audios en la fila" : !pending ? (failed ? "Terminado" : "Todo listo") : total = 1 ? "Pasando a texto" : "Pasando a texto · " this.queueDone.Length " de " total " listos"
        if this.queueTitle.Text != title
            this.queueTitle.Text := title
        for slot,view in this.queueRows {
            item := slot <= items.Length ? items[slot] : 0
            view.item := item
            view.row.Visible := view.close.Visible := IsObject(item)
            if !IsObject(item)
                continue
            key := item.title "|" item.state "|" item.percent "|" item.detail
            if view.key != key {
                view.key := key,this.buttons[view.row.Hwnd].item := item,this.PaintButton(view.row,"")
                this.buttons[view.close.Hwnd].hint := item.state = "active" ? "Detener (lo avanzado se guarda)" : item.state = "waiting" ? "Quitar de la fila" : "Quitar de esta lista (no borra nada)"
                this.buttons[view.row.Hwnd].hint := item.state = "done" ? "Leer el texto" : item.state = "error" || item.state = "cancelled" ? "Abrir para continuar" : ""
            }
        }
        shown := Min(items.Length,this.queueRows.Length),y := 62+shown*66
        more := items.Length-shown
        this.queueMore.Visible := more > 0
        if more > 0 {
            if this.queueMore.Text != "y " more " más"
                this.queueMore.Text := "y " more " más"
            this.queueMore.Move(20,y),y += 28
        }
        icons := Map("low","leaf","normal","gauge","high","bolt")
        this.SetButton(this.queuePower,this.PowerNames()[this.cfg["power"]],,icons[this.cfg["power"]])
        if this.queueHeight != y+62 {
            this.queueHeight := y+62
            this.queuePower.Move(20,y+6),this.queueAdd.Move(245,y+6)
            if DllCall("IsWindowVisible","ptr",this.queueWindow.Hwnd)
                this.queueWindow.Show("NoActivate h" this.queueHeight)
            DllCall("RedrawWindow","ptr",this.queueWindow.Hwnd,"ptr",0,"ptr",0,"uint",0x85)
        }
    }

    ; Franja del panel principal: qué se está pasando a texto, cuánto lleva y cuántos son.
    UpdateStrip() {
        item := IsObject(this.task) ? this.task.item : this.queueRunning && this.queue.Length ? this.queue[1] : 0
        if IsObject(item) {
            total := this.QueueTotal()
            count := total > 1 ? this.queueDone.Length+1 " de " total " · " : ""
            view := {title:item.title,detail:count (item.state = "waiting" ? "Por empezar" : item.detail),percent:item.percent,state:item.state}
        } else {
            ready := 0,failed := 0,last := 0
            for done in this.queueDone {
                ready += done.state = "done",failed += done.state = "error"
                last := IsObject(last) ? last : done
            }
            if !IsObject(last)
                return
            view := {title:this.queueDone.Length = 1 ? last.title : ready = 1 ? "1 audio listo" : ready " audios listos",percent:100,state:failed ? "error" : "done",
                detail:failed ? (failed = 1 ? "Uno necesita tu atención" : failed " necesitan tu atención") : ready = 1 ? "Ya es texto · pulsa para leerlo" : "Ya son texto · pulsa para leerlos"}
        }
        key := view.title "|" view.detail "|" view.percent "|" view.state
        if key != this.stripKey
            this.stripKey := key,this.stripView := view,this.PaintButton(this.strip,"")
    }
