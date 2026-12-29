; Carpetas para organizar las sesiones, con emoji y color (como SnapDrawer). Son etiquetas de Captura: ningún archivo cambia de lugar.
    InitFolders() {
        this.folders := [],this.folderStyles := Map(),this.sessionFolder := Map(),this.folderColors := ["","FF5C5C","FF9F43","FFD23F","4CD97B","2DD4BF","3EA6FF","B18CFF","FF7AC6"]
        this.folderStyles.CaseSense := "Off",this.sessionFolder.CaseSense := "Off"
        this.folderView := "",this.pickerWindow := 0,this.styleWindow := 0,this.pickerTargets := [],this.pickerThen := 0,this.styleFolder := ""
        this.emojiCache := Map(),this.emojiTarget := 0,this.emojiWriter := 0,this.historyIcons := 0
        path := this.data "\carpetas.txt"
        if FileExist(path)
            for line in StrSplit(FileRead(path,"UTF-8"),"`n","`r") {
                part := StrSplit(line,"|")
                if part.Length = 4 && part[1] = "carpeta" && part[2] != "" && !this.folderStyles.Has(part[2])
                    this.folders.Push(part[2]),this.folderStyles[part[2]] := {emoji:part[3],color:RegExMatch(part[4],"i)^[0-9A-F]{6}$") ? part[4] : ""}
                else if part.Length = 3 && part[1] = "sesion" && this.folderStyles.Has(part[3])
                    this.sessionFolder[part[2]] := part[3]
            }
        if !this.folderStyles.Has(this.cfg["folder"])
            this.cfg["folder"] := ""
    }

    SaveFolders() {
        text := ""
        for name in this.folders
            text .= "carpeta|" name "|" this.folderStyles[name].emoji "|" this.folderStyles[name].color "`n"
        for id,name in this.sessionFolder
            text .= "sesion|" id "|" name "`n"
        ; Primero una copia completa: un apagón a media escritura no borra la organización.
        try {
            file := FileOpen(this.data "\carpetas.tmp","w","UTF-8")
            file.Write(text),file.Close()
            FileMove(this.data "\carpetas.tmp",this.data "\carpetas.txt",true)
        } catch
            this.Flash("No se pudo guardar la organización. Inténtalo de nuevo.")
    }

    ; El nombre de la carpeta de cada sesión es único y no cambia aunque se mueva la carpeta principal.
    SessionId(project) {
        SplitPath(RTrim(project,"\"),&id)
        return id
    }

    FolderOf(project) {
        return project = "" ? "" : this.sessionFolder.Get(this.SessionId(project),"")
    }

    StyleOf(name) {
        return this.folderStyles.Has(name) ? this.folderStyles[name] : {emoji:"",color:""}
    }

    CleanName(text) {
        return SubStr(Trim(RegExReplace(text,"[|\x00-\x1F]+"," ")),1,60)
    }

    CreateFolder(name,emoji := "",color := "") {
        name := this.CleanName(name)
        if name != "" && !this.folderStyles.Has(name)
            this.folders.Push(name),this.folderStyles[name] := {emoji:emoji,color:color},this.SaveFolders()
        return name
    }

    AssignFolder(projects,name) {
        for project in projects
            if name = "" {
                if this.sessionFolder.Has(this.SessionId(project))
                    this.sessionFolder.Delete(this.SessionId(project))
            } else
                this.sessionFolder[this.SessionId(project)] := name
        this.SaveFolders(),this.FoldersChanged()
    }

    ; Las sesiones nuevas van solas a la carpeta elegida en «Guardar aquí las próximas».
    FileNewSession(project) {
        if this.cfg["folder"] != "" && project != "" && !this.sessionFolder.Has(this.SessionId(project))
            this.AssignFolder([project],this.cfg["folder"])
    }

    PinFolder(name) {
        this.cfg["folder"] := name,this.Persist(),this.FoldersChanged()
        this.Flash(name = "" ? "Las próximas sesiones ya no irán a una carpeta." : "Las próximas sesiones irán a «" name "».")
    }

    RenameFolder(name,next) {
        next := this.CleanName(next)
        if next = "" || next == name
            return name
        if next != name && this.folderStyles.Has(next) {
            this.Flash("Ya tienes una carpeta con ese nombre.")
            return name
        }
        style := this.folderStyles[name],this.folderStyles.Delete(name),this.folderStyles[next] := style
        for i,folder in this.folders
            if folder = name
                this.folders[i] := next
        moved := []
        for id,folder in this.sessionFolder
            if folder = name
                moved.Push(id)
        for id in moved
            this.sessionFolder[id] := next
        if this.cfg["folder"] = name
            this.cfg["folder"] := next,this.Persist()
        if this.folderView = name
            this.folderView := next
        this.SaveFolders(),this.FoldersChanged()
        return next
    }

    DeleteFolder(name) {
        count := 0
        for id,folder in this.sessionFolder
            count += folder = name
        if count && MsgBox("Se quitará la carpeta «" name "». " (count = 1 ? "Su sesión se conserva" : "Sus " count " sesiones se conservan") ", sin carpeta.","Quitar carpeta","YesNo Icon? 4096") != "Yes"
            return
        ids := []
        for id,folder in this.sessionFolder
            if folder = name
                ids.Push(id)
        for id in ids
            this.sessionFolder.Delete(id)
        for i,folder in this.folders
            if folder = name {
                this.folders.RemoveAt(i)
                break
            }
        this.folderStyles.Delete(name)
        if this.cfg["folder"] = name
            this.cfg["folder"] := "",this.Persist()
        if this.folderView = name
            this.folderView := ""
        if IsObject(this.styleWindow)
            this.styleWindow.Hide()
        this.SaveFolders(),this.FoldersChanged()
    }

    FoldersChanged() {
        this.UpdateFolderChip()
        if IsObject(this.sessionsWindow)
            this.FilterHistory()
        if IsObject(this.pickerWindow) && DllCall("IsWindowVisible","ptr",this.pickerWindow.Hwnd)
            this.RefreshPicker()
    }

    ; Etiqueta junto al nombre de la sesión abierta; sin sesión, la carpeta donde caerán las próximas.
    UpdateFolderChip() {
        data := this.buttons[this.folderChip.Hwnd]
        name := this.project != "" ? this.FolderOf(this.project) : this.cfg["folder"]
        style := this.StyleOf(name),pinned := this.project = "" && name != ""
        visible := this.project != "" || pinned
        key := name "|" style.emoji "|" style.color "|" pinned
        if data.key != key {
            data.key := key,data.pinned := pinned
            data.hint := pinned ? "Las próximas sesiones irán a esta carpeta" : name = "" ? "Guardar esta sesión en una carpeta" : "Cambiar de carpeta"
            this.PaintButton(this.folderChip,name)
        }
        if this.folderChip.Visible != visible {
            this.folderChip.Visible := visible
            this.main.GetClientPos(,,&width)
            this.fileLabel.Move(18,232,width-36-(visible ? 132 : 0),24)
        }
    }

    ChipClicked() {
        this.OpenPicker(this.project != "" ? [this.project] : [])
    }

    ; ---------- Lista de sesiones ----------
    SideItems() {
        counts := Map(),counts.CaseSense := "Off",loose := 0,total := 0
        for item in this.historyRows {
            if item.deleted != ""
                continue
            total += 1,name := this.FolderOf(item.path)
            if name = ""
                loose += 1
            else
                counts[name] := counts.Get(name,0)+1
        }
        items := [{name:"Todas",kind:"all",view:"",count:total}]
        for name in this.folders
            items.Push({name:name,kind:"folder",view:name,count:counts.Get(name,0)})
        if this.folders.Length
            items.Push({name:"Sin carpeta",kind:"none",view:"|",count:loose})
        items.Push({name:"Nueva carpeta",kind:"new",view:"",count:0})
        return items
    }

    RefreshSide() {
        data := this.buttons[this.historySide.Hwnd],data.items := this.SideItems(),data.sel := 1
        for i,item in data.items
            if item.view != "" && item.view = this.folderView
                data.sel := i
        this.PaintButton(this.historySide,"")
    }

    ClickSide() {
        hit := this.GridAt(this.historySide)
        if !hit
            return
        item := this.buttons[this.historySide.Hwnd].items[hit.index]
        if item.kind = "new"
            this.OpenPicker([],,true)
        else if item.kind = "folder" && hit.edge
            this.OpenStyle(item.name)
        else
            this.folderView := item.view,this.FilterHistory()
    }

    SideMenu() {
        hit := this.GridAt(this.historySide)
        if hit && this.buttons[this.historySide.Hwnd].items[hit.index].kind = "folder"
            this.FolderMenu(this.buttons[this.historySide.Hwnd].items[hit.index].name)
    }

    FolderMenu(name) {
        options := Menu(),pinned := this.cfg["folder"] = name
        options.Add("Nombre, emoji y color…",(*) => this.OpenStyle(name))
        options.Add("Guardar aquí las próximas",(*) => this.PinFolder(pinned ? "" : name))
        if pinned
            options.Check("Guardar aquí las próximas")
        options.Add()
        options.Add("Quitar carpeta",(*) => this.DeleteFolder(name))
        options.Show()
    }

    HistoryFolder() {
        paths := []
        for item in this.HistorySelected()
            if item.deleted = ""
                paths.Push(item.path)
        if paths.Length
            this.OpenPicker(paths)
    }

    ; Un icono por carpeta para la lista: el emoji sobre su color.
    FolderIcon(name) {
        id := name = "" ? "" : name "|" this.StyleOf(name).emoji "|" this.StyleOf(name).color
        if !IsObject(this.historyIcons) {
            size := Round(28*A_ScreenDPI/96)
            this.historyIcons := {list:DllCall("comctl32\ImageList_Create","int",size,"int",size,"uint",0x21,"int",8,"int",8,"ptr"),size:size,known:Map()}
            this.historyList.SetImageList(this.historyIcons.list,1)
        }
        icons := this.historyIcons
        if !icons.known.Has(id) {
            bitmap := 0,graphics := 0,icon := 0,s := icons.size/28
            DllCall("gdiplus\GdipCreateBitmapFromScan0","int",icons.size,"int",icons.size,"int",0,"int",0x26200A,"ptr",0,"ptr*",&bitmap)
            DllCall("gdiplus\GdipGetImageGraphicsContext","ptr",bitmap,"ptr*",&graphics)
            DllCall("gdiplus\GdipSetSmoothingMode","ptr",graphics,"int",4),DllCall("gdiplus\GdipSetTextRenderingHint","ptr",graphics,"int",3)
            DllCall("gdiplus\GdipScaleWorldTransform","ptr",graphics,"float",s,"float",s,"int",0)
            this.PaintTile({g:graphics,w:28,h:28},name,2,2,24)
            DllCall("gdiplus\GdipCreateHICONFromBitmap","ptr",bitmap,"ptr*",&icon)
            icons.known[id] := DllCall("comctl32\ImageList_ReplaceIcon","ptr",icons.list,"int",-1,"ptr",icon,"int")+1
            DllCall("DestroyIcon","ptr",icon),DllCall("gdiplus\GdipDeleteGraphics","ptr",graphics),DllCall("gdiplus\GdipDisposeImage","ptr",bitmap)
        }
        return icons.known[id]
    }

    ; ---------- Elegir carpeta ----------
    ; targets: sesiones que se guardarán; sin ellas se elige dónde caerán las próximas. create: sólo crear.
    OpenPicker(targets,then := 0,create := false) {
        if this.folded
            this.ShowMain()
        this.pickerTargets := targets,this.pickerCreate := create
        if !IsObject(this.pickerWindow) {
            g := Gui("+AlwaysOnTop -MaximizeBox +Owner" this.main.Hwnd,"Carpetas · Captura")
            this.pickerWindow := g,this.Dark(g)
            this.pickerTitle := g.AddText("x20 y18 w420 h30","")
            this.pickerTitle.SetFont("s16 bold")
            this.pickerSearch := this.Field(g,20,60,420,"Limit60")
            SendMessage(0x1501,1,StrPtr("Busca o escribe una nueva"),this.pickerSearch)
            this.pickerSearch.OnEvent("Change",(*) => this.RefreshPicker(true))
            this.pickerGrid := this.Grid(g,20,104,420,252,2,42,(*) => this.ClickPicker())
            this.pickerGrid.OnEvent("ContextMenu",(*) => this.PickerMenu())
            this.pickerPin := this.Switch(g,"Guardar aquí también las próximas","Hasta que lo apagues","pin",20,366,420,54,0)
            this.pickerKeys := this.KeyStrip(g,20,430,420,30,[[["Enter"],"Elegir"],[["F2"],"Emoji y color"],[["Esc"],"Cerrar"]])
            g.OnEvent("Close",(*) => g.Hide()),g.OnEvent("Escape",(*) => g.Hide())
            this.ThemeControls(g)
        }
        this.pickerTitle.Text := create ? "Nueva carpeta" : !targets.Length ? "¿Dónde van las próximas?" : targets.Length = 1 ? "¿En qué carpeta?" : "¿Dónde van estas " targets.Length "?"
        this.pickerPin.Value := !targets.Length && !create || (this.cfg["folder"] != "" && targets.Length && this.FolderOf(targets[1]) = this.cfg["folder"])
        this.pickerPin.control.Visible := targets.Length > 0
        this.pickerPinned := this.pickerPin.Value
        this.pickerKeys.Visible := this.cfg["keys"] = "1"
        this.pickerSearch.Value := "",this.RefreshPicker(true)
        this.Reveal(this.pickerWindow,"w460 h" (this.cfg["keys"] = "1" ? 468 : 436))
        this.pickerSearch.Focus()
    }

    RefreshPicker(reset := false) {
        data := this.buttons[this.pickerGrid.Hwnd],typed := this.CleanName(this.pickerSearch.Value),items := [],first := [],exact := false
        for name in this.folders {
            at := typed = "" ? 1 : this.FindText(name,typed)
            exact := exact || name = typed
            if at
                (at = 1 && typed != "" ? first : items).Push({name:name,kind:"folder",count:-1})
        }
        first.Push(items*)
        if typed != "" && !exact
            first.Push({name:typed,kind:"create",count:-1})
        if typed = "" && !this.folders.Length
            ; Para empezar sin pensar: tres ideas listas para usar.
            for idea in [["Juntas","💼","3EA6FF"],["Clases","🎓","4CD97B"],["Ideas","💡","FFD23F"]]
                first.Push({name:idea[1],kind:"idea",emoji:idea[2],color:idea[3],count:-1})
        if typed = "" && !this.pickerCreate && (this.pickerTargets.Length ? this.FolderOf(this.pickerTargets[1]) : this.cfg["folder"]) != ""
            first.Push({name:"Sin carpeta",kind:"none",count:-1})
        data.items := first
        if reset
            data.top := 0,data.sel := typed != "" && first.Length ? 1 : 0
        data.sel := Min(data.sel,first.Length)
        this.PaintButton(this.pickerGrid,"")
    }

    PickerMove(step) {
        data := this.buttons[this.pickerGrid.Hwnd]
        if !data.items.Length
            return
        data.sel := data.sel ? Max(1,Min(data.items.Length,data.sel+step)) : 1
        this.KeepVisible(data),this.PaintButton(this.pickerGrid,"")
    }

    ClickPicker() {
        hit := this.GridAt(this.pickerGrid)
        if !hit
            return
        data := this.buttons[this.pickerGrid.Hwnd],data.sel := hit.index
        if hit.edge && data.items[hit.index].kind = "folder"
            this.OpenStyle(data.items[hit.index].name)
        else
            this.PickerAccept()
    }

    PickerMenu() {
        hit := this.GridAt(this.pickerGrid)
        if hit && this.buttons[this.pickerGrid.Hwnd].items[hit.index].kind = "folder"
            this.FolderMenu(this.buttons[this.pickerGrid.Hwnd].items[hit.index].name)
    }

    PickerStyle() {
        data := this.buttons[this.pickerGrid.Hwnd]
        if !data.sel && data.items.Length
            data.sel := 1
        if data.sel && data.items[data.sel].kind = "folder"
            this.OpenStyle(data.items[data.sel].name)
    }

    PickerAccept() {
        data := this.buttons[this.pickerGrid.Hwnd]
        if !data.sel
            return
        item := data.items[data.sel],name := item.kind = "none" ? "" : item.name,fresh := item.kind = "create"
        if fresh || item.kind = "idea"
            name := this.CreateFolder(name,item.kind = "idea" ? item.emoji : "",item.kind = "idea" ? item.color : "")
        this.pickerWindow.Hide()
        if this.pickerTargets.Length {
            this.AssignFolder(this.pickerTargets,name)
            ; Sólo cambia dónde van las próximas si la persona movió el interruptor (o ya iban aquí).
            if this.pickerPin.Value && name != this.cfg["folder"]
                this.PinFolder(name)
            else if !this.pickerPin.Value && this.pickerPinned
                this.PinFolder("")
        } else if !this.pickerCreate
            this.PinFolder(name)
        else
            this.folderView := name,this.FoldersChanged()
        if fresh
            this.OpenStyle(name)
    }

    ; ---------- Nombre, emoji y color ----------
    OpenStyle(name) {
        if IsObject(this.styleWindow) && DllCall("IsWindowVisible","ptr",this.styleWindow.Hwnd)
            this.CloseStyle()
        this.styleFolder := name
        if !IsObject(this.styleWindow) {
            g := Gui("+AlwaysOnTop -MaximizeBox +Owner" this.main.Hwnd,"Personalizar carpeta · Captura")
            this.styleWindow := g,this.Dark(g)
            this.stylePreview := this.Button(g,"","",20,18,52,52,0,"0F0F0F","tile")
            this.styleName := this.Field(g,84,28,336,"Limit60")
            this.styleColors := this.Button(g,"","",20,84,400,40,(*) => this.ClickColor(),"0F0F0F","colors")
            this.styleSearch := this.Field(g,20,136,400,"Limit40")
            SendMessage(0x1501,1,StrPtr("Busca un emoji o pega el tuyo"),this.styleSearch)
            this.styleSearch.OnEvent("Change",(*) => this.RefreshEmojis(true))
            this.styleGrid := this.Grid(g,20,178,400,200,10,40,(*) => this.ClickEmoji(),"emojis")
            this.Button(g,"Quitar carpeta","trash",20,392,160,38,(*) => this.DeleteFolder(this.styleFolder),"0F0F0F")
            this.Button(g,"Listo","check",260,392,160,38,(*) => this.CloseStyle(),"FF0033")
            g.OnEvent("Close",(*) => this.CloseStyle()),g.OnEvent("Escape",(*) => this.CloseStyle())
            this.ThemeControls(g)
        }
        this.styleName.Value := name,this.styleSearch.Value := ""
        this.RefreshEmojis(true),this.RefreshStyle()
        this.Reveal(this.styleWindow,"w440 h446")
        this.styleSearch.Focus()
    }

    CloseStyle() {
        this.styleWindow.Hide()
        if this.folderStyles.Has(this.styleFolder)
            this.RenameFolder(this.styleFolder,this.styleName.Value)
    }

    RefreshStyle() {
        for control in [this.stylePreview,this.styleColors,this.styleGrid]
            this.PaintButton(control,this.styleFolder)
    }

    RefreshEmojis(reset := false) {
        typed := Trim(this.styleSearch.Value),words := typed != "" ? [typed] : StrSplit(this.styleFolder,[" ","-","_","."])
        first := [],others := []
        for item in this.EmojiList() {
            match := false
            for word in words
                match := match || ((typed != "" || StrLen(word) > 2) && this.FindText(item.words," " word))
            (match ? first : others).Push(item.emoji)
        }
        if typed = ""
            first.Push(others*)
        ; Cualquier emoji pegado sirve, aunque no esté en la lista.
        else if RegExMatch(typed,"[^\x00-\x{2000}]") && !RegExMatch(typed,"[|\x00-\x1F]")
            first := [typed]
        data := this.buttons[this.styleGrid.Hwnd],data.items := first
        if reset
            data.top := 0
        this.PaintButton(this.styleGrid,this.styleFolder)
    }

    SetStyle(what,value) {
        style := this.folderStyles[this.styleFolder],style.%what% := style.%what% = value ? "" : value
        this.SaveFolders(),this.RefreshStyle(),this.FoldersChanged()
    }

    ClickEmoji() {
        if hit := this.GridAt(this.styleGrid)
            this.SetStyle("emoji",this.buttons[this.styleGrid.Hwnd].items[hit.index])
    }

    ClickColor() {
        MouseGetPos(&x),WinGetPos(&left,,,,"ahk_id " this.styleColors.Hwnd)
        index := Floor((x-left)/(40*A_ScreenDPI/96))+1
        if index <= this.folderColors.Length
            this.SetStyle("color",this.folderColors[index])
        else if (color := this.AskColor(this.StyleOf(this.styleFolder).color)) != ""
            this.folderStyles[this.styleFolder].color := "",this.SetStyle("color",color)
    }

    AskColor(current) {
        static custom := Buffer(64,0xFF)
        size := A_PtrSize = 8 ? 72 : 36,data := Buffer(size,0)
        NumPut("uint",size,data,0),NumPut("ptr",this.styleWindow.Hwnd,data,A_PtrSize)
        NumPut("uint",this.Color(current = "" ? "3EA6FF" : current),data,3*A_PtrSize),NumPut("ptr",custom.Ptr,data,4*A_PtrSize),NumPut("uint",3,data,5*A_PtrSize)
        if !DllCall("comdlg32\ChooseColorW","ptr",data)
            return ""
        color := NumGet(data,3*A_PtrSize,"uint")
        return Format("{:02X}{:02X}{:02X}",color & 255,(color >> 8) & 255,(color >> 16) & 255)
    }

    ; Encuentra «robotica» en «Robótica».
    FindText(text,part) {
        return 1+DllCall("FindNLSStringEx","ptr",0,"uint",0x400030,"str",text,"int",-1,"str",part,"int",-1,"ptr",0,"ptr",0,"ptr",0,"ptr",0)
    }

    ; Campo de una línea con su texto centrado en una caja del mismo color.
    Field(g,x,y,width,options := "") {
        back := g.AddText("x" x " y" y " w" width " h32 +0x4000000 Background272727")
        control := g.AddEdit("x" x+10 " y" y+6 " w" width-20 " h20 -E0x200 Background272727 cF1F1F1 " options)
        back.OnEvent("Click",(*) => control.Focus())
        control.back := back
        return control
    }

    MoveField(control,x,y,width) {
        control.back.Move(x,y,width,32),control.Move(x+10,y+6,width-20,20)
    }

    ; ---------- Cuadrículas dibujadas ----------
    Grid(g,x,y,width,height,columns,row,clicked,kind := "folders") {
        control := this.Button(g,"","",x,y,width,height,clicked,"0F0F0F",kind),data := this.buttons[control.Hwnd]
        data.items := [],data.cols := columns,data.row := row
        ; En los emojis el segundo clic quitaría el que se acaba de poner.
        if kind != "emojis"
            control.OnEvent("DoubleClick",clicked)
        return control
    }

    ; Casilla bajo el mouse; edge indica el lápiz de la derecha.
    GridAt(control) {
        data := this.buttons[control.Hwnd],s := A_ScreenDPI/96
        MouseGetPos(&x,&y),WinGetPos(&left,&top,,,"ahk_id " control.Hwnd)
        x := (x-left)/s,y := (y-top)/s,width := data.width/data.cols
        if x < 0 || y < 0 || x >= data.width || y >= Floor(data.height/data.row)*data.row
            return 0
        index := (data.top+Floor(y/data.row))*data.cols+Floor(x/width)+1
        return index <= data.items.Length ? {index:index,edge:Mod(x,width) > width-34} : 0
    }

    KeepVisible(data) {
        rows := Floor(data.height/data.row),line := Ceil(data.sel/data.cols)-1
        data.top := Max(line-rows+1,Min(data.top,line))
    }

    HoverGrid(hwnd) {
        for id in this.hovered != hwnd ? [this.hovered,hwnd] : [hwnd] {
            if !this.buttons.Has(id) || !this.buttons[id].cols
                continue
            data := this.buttons[id],hit := id = hwnd ? this.GridAt(data.control) : 0,hot := hit ? hit.index : 0
            if data.hot != hot
                data.hot := hot,this.PaintButton(data.control,data.text)
        }
    }

    Wheel(wParam,lParam,msg,hwnd) {
        MouseGetPos(,,,&target,2)
        if !target || !this.buttons.Has(target) || !this.buttons[target].cols
            return
        data := this.buttons[target],rows := Floor(data.height/data.row)
        delta := (wParam >> 16) & 0xFFFF
        top := Max(0,Min(Ceil(data.items.Length/data.cols)-rows,data.top+(delta > 0x7FFF ? 1 : -1)))
        if top != data.top
            data.top := top,this.PaintButton(data.control,data.text)
        return 0
    }

    PaintTile(c,name,x,y,size) {
        style := this.StyleOf(name)
        if style.color != ""
            this.Box(c,x,y,size,size,size*.28,style.color,95)
        if style.emoji != ""
            this.Emoji(c,style.emoji,x+size/2,y+size/2,size*.62)
        else
            this.Glyph(c,name = "" ? "text" : "folder",x+size/2,y+size/2,size*.56,style.color != "" ? "F1F1F1" : "8A8A8A")
    }

    PaintFolders(c,d) {
        if !d.cols
            return
        rows := Floor(c.h/d.row),width := c.w/d.cols
        Loop rows*d.cols {
            i := d.top*d.cols+A_Index
            if i > d.items.Length
                break
            item := d.items[i],x := Mod(A_Index-1,d.cols)*width,y := ((A_Index-1)//d.cols)*d.row,w := width-4,h := d.row-4,hot := i = d.hot
            if hot || i = d.sel
                this.Box(c,x,y,w,h,10,hot ? "2B2B2B" : "212121")
            folder := item.kind = "folder" || item.kind = "idea",style := item.kind = "idea" ? {emoji:item.emoji,color:item.color} : folder ? this.StyleOf(item.name) : {emoji:"",color:""}
            if style.emoji != ""
                this.Emoji(c,style.emoji,x+20,y+h/2,18)
            else
                this.Glyph(c,Map("all","list","none","minus","new","add","create","add").Get(item.kind,"folder"),x+20,y+h/2,15,folder ? "AAAAAA" : "8A8A8A")
            text := item.kind = "create" ? "Crear «" item.name "»" : item.name
            pinned := folder && item.name = this.cfg["folder"],room := w-46-(item.kind = "folder" || item.count > 0 ? 32 : 6)
            if style.color != ""
                this.Box(c,x+36,y+h/2-12,Min(room+8,this.TextWidth(c,text,13)+14),24,8,style.color,i = d.sel || hot ? 140 : 94)
            this.Write(c,text,x+42,y,room,h,13,folder || item.kind = "all" ? "F1F1F1" : "AAAAAA",0,i = d.sel ? "Segoe UI Semibold" : "Segoe UI")
            if item.kind = "folder" && hot
                this.Glyph(c,"palette",x+w-18,y+h/2,14,"F1F1F1")
            else if pinned
                this.Glyph(c,"pin",x+w-18,y+h/2,12,"3EA6FF")
            else if item.count > 0
                this.Write(c,item.count,x+w-44,y,34,h,12,"8A8A8A",2)
        }
        this.PaintScroll(c,d,rows)
    }

    PaintEmojis(c,d) {
        if !d.cols
            return
        rows := Floor(c.h/d.row),chosen := this.StyleOf(this.styleFolder).emoji
        if !d.items.Length
            this.Write(c,"No está en la lista. Copia cualquier emoji y pégalo arriba con Ctrl + V.",20,0,c.w-40,60,13,"8A8A8A",1,,true)
        Loop rows*d.cols {
            i := d.top*d.cols+A_Index
            if i > d.items.Length
                break
            x := Mod(A_Index-1,d.cols)*d.row,y := ((A_Index-1)//d.cols)*d.row
            if d.items[i] = chosen
                this.Box(c,x+2,y+2,36,36,10,"3EA6FF"),this.Box(c,x+4,y+4,32,32,8,"16344B")
            else if i = d.hot
                this.Box(c,x+2,y+2,36,36,10,"2B2B2B")
            this.Emoji(c,d.items[i],x+20,y+20,20)
        }
        this.PaintScroll(c,d,rows)
    }

    PaintScroll(c,d,rows) {
        total := Ceil(d.items.Length/d.cols)
        if total <= rows
            return
        size := Max(24,c.h*rows/total)
        this.Box(c,c.w-3,(c.h-size)*d.top/(total-rows),3,size,1.5,"3F3F3F")
    }

    PaintColors(c) {
        chosen := this.StyleOf(this.styleFolder).color,known := false
        Loop this.folderColors.Length+1 {
            x := (A_Index-1)*40+20,last := A_Index > this.folderColors.Length,color := last ? "" : this.folderColors[A_Index]
            known := known || (color != "" && color = chosen)
            if last && chosen != "" && !known
                color := chosen
            if color = chosen && (!last || color != "")
                this.Box(c,x-15,5,30,30,15,"F1F1F1"),this.Box(c,x-13,7,26,26,13,"0F0F0F")
            this.Box(c,x-10,10,20,20,10,color != "" ? color : "272727")
            if last
                this.Glyph(c,"add",x,20,10,color = "" ? "AAAAAA" : "0F0F0F")
            else if color = ""
                this.Glyph(c,"close",x,20,9,"AAAAAA")
        }
    }

    PaintChip(c,d,name) {
        w := c.w,h := c.h,style := this.StyleOf(name),hover := this.hovered = d.control.Hwnd,text := name = "" ? "Organizar" : name
        long := Min(w-32,this.TextWidth(c,text,12)+4),width := long+(d.pinned ? 44 : 32),x := w-width
        this.Box(c,x,0,width,h,h/2,style.color != "" ? style.color : hover ? "2B2B2B" : "212121",style.color != "" ? (hover ? 140 : 94) : 255)
        if style.emoji != ""
            this.Emoji(c,style.emoji,x+14,h/2,13)
        else
            this.Glyph(c,"folder",x+14,h/2,12,name = "" ? "AAAAAA" : "F1F1F1")
        this.Write(c,text,x+24,-1,Min(long,w-24-(d.pinned ? 18 : 6)),h,12,name = "" ? "AAAAAA" : "F1F1F1")
        if d.pinned
            this.Glyph(c,"pin",w-13,h/2,10,"3EA6FF")
    }

    ; ---------- Emojis a color (Direct2D, igual que SnapDrawer) ----------
    Emoji(c,emoji,cx,cy,size) {
        s := A_ScreenDPI/96,px := Max(8,Round(size*s)),side := Round(px*1.5),id := emoji "|" px
        if !this.emojiCache.Has(id)
            this.emojiCache[id] := this.DrawEmoji(emoji,px,side)
        if !this.emojiCache[id] {
            this.Write(c,emoji,cx-size,cy-size,size*2,size*2,size,"F1F1F1",1,"Segoe UI Emoji")
            return
        }
        x := Round(cx*s-side/2)/s,y := Round(cy*s-side/2)/s
        DllCall("gdiplus\GdipDrawImageRect","ptr",c.g,"ptr",this.emojiCache[id],"float",x,"float",y,"float",side/s,"float",side/s)
    }

    DrawEmoji(emoji,px,side) {
        picture := 0,brush := 0,format := 0
        try {
            if !this.emojiTarget {
                for library in ["d2d1","dwrite"]
                    DllCall("LoadLibrary","str",library,"ptr")
                id := Buffer(16),factory := 0,writer := 0,target := 0,props := Buffer(28,0)
                DllCall("ole32\CLSIDFromString","str","{06152247-6F50-465A-9245-118BFD3B6007}","ptr",id)
                DllCall("d2d1\D2D1CreateFactory","uint",0,"ptr",id,"ptr",0,"ptr*",&factory,"hresult")
                DllCall("ole32\CLSIDFromString","str","{B859EE5A-D838-4B5B-A2E8-1ADC7D93DB48}","ptr",id)
                DllCall("dwrite\DWriteCreateFactory","uint",0,"ptr",id,"ptr*",&writer,"hresult")
                NumPut("uint",1,"uint",87,"uint",1,"float",96,"float",96,props)
                ComCall(16,factory,"ptr",props,"ptr*",&target)
                this.emojiWriter := writer,this.emojiTarget := target
            }
            target := this.emojiTarget,bits := 0
            dc := DllCall("CreateCompatibleDC","ptr",0,"ptr"),info := Buffer(40,0)
            NumPut("uint",40,"int",side,"int",-side,"ushort",1,"ushort",32,info)
            bitmap := DllCall("CreateDIBSection","ptr",dc,"ptr",info,"uint",0,"ptr*",&bits,"ptr",0,"uint",0,"ptr")
            previous := DllCall("SelectObject","ptr",dc,"ptr",bitmap,"ptr")
            area := Buffer(16,0),rect := Buffer(16,0),white := Buffer(16)
            NumPut("int",side,"int",side,area,8),NumPut("float",side,"float",side,rect,8),NumPut("float",1,"float",1,"float",1,"float",1,white)
            ComCall(57,target,"ptr",dc,"ptr",area)
            ComCall(15,this.emojiWriter,"str","Segoe UI Emoji","ptr",0,"int",400,"int",0,"int",5,"float",px,"str","","ptr*",&format)
            ComCall(3,format,"int",2),ComCall(4,format,"int",2),ComCall(5,format,"int",1)
            ComCall(8,target,"ptr",white,"ptr",0,"ptr*",&brush)
            ComCall(34,target,"int",2,"int"),ComCall(48,target,"int"),ComCall(47,target,"ptr",0,"int")
            ComCall(27,target,"str",emoji,"uint",StrLen(emoji),"ptr",format,"ptr",rect,"ptr",brush,"int",4,"int",0,"int")
            ComCall(49,target,"ptr",0,"ptr",0),DllCall("GdiFlush")
            ; La imagen usa la memoria de este mapa de bits: se conserva a propósito, son pocos y pequeños.
            DllCall("gdiplus\GdipCreateBitmapFromScan0","int",side,"int",side,"int",side*4,"int",0xE200B,"ptr",bits,"ptr*",&picture)
            DllCall("SelectObject","ptr",dc,"ptr",previous),DllCall("DeleteDC","ptr",dc)
        }
        for item in [brush,format]
            if item
                ObjRelease(item)
        return picture
    }

    ; Emoji y palabras para buscarlo, en español e inglés.
    EmojiList() {
        static list := []
        if list.Length
            return list
        text := "
        (
⛏️ minecraft mine pick mina pico
🎮 game games gaming play juego juegos steam xbox control
🕹️ arcade retro joystick
🎬 video videos movie film pelicula peliculas cine youtube
🎥 camera record recording camara grabar
📺 tv series stream television
📷 photo photos picture foto fotos camera camara
🖼️ image images art thumbnail imagen imagenes miniatura miniaturas arte
🎨 design paint draw diseño pintar dibujo dibujos arte
✏️ pencil write edit lapiz escribir editar
🤝 meeting deal agreement junta juntas reunion reuniones acuerdo cliente clientes
🗓️ agenda schedule week semana calendario
📋 list requirements requisitos lista pendientes minuta
📝 notes homework memo notas tarea tareas apuntes examen examenes
📚 books study class classes libros estudio clase clases escuela historia
📖 book read reading libro leer lectura
🎓 school university degree escuela universidad graduacion clases
🏫 school building escuela colegio
🧮 math calculator matematicas calculo
📐 geometry ruler math geometria regla matematicas
🧪 chemistry lab test quimica laboratorio prueba pruebas
🔬 science biology ciencia biologia microscopio
🔭 astronomy space telescope astronomia fisica
⚛️ physics atom react fisica atomo
🧬 dna genetics biology biologia genetica
🤖 robot robots robotics ai robotica ia
💡 idea ideas light electric luz foco circuito circuitos
🔌 plug electric circuit enchufe electronica circuito circuitos arduino
🔋 battery bateria pila
⚡ energy fast power energia rapido electricidad
🔧 tool fix repair herramienta arreglar taller
🛠️ tools build project herramientas proyecto proyectos
⚙️ settings config gear ajustes configuracion
💻 laptop computer code programming computadora codigo programacion
🖥️ desktop computer pc screen pantalla computadora escritorio
⌨️ keyboard teclado
🖱️ mouse raton
📱 phone mobile app apps celular telefono movil
💾 save disk database guardar disco base datos
🗄️ database archive files base datos archivo archivos
🌐 web internet site browser pagina sitio navegador
🐛 bug bugs error errors errores
⚠️ warning alert error aviso alerta errores
🔒 private security password privado seguridad
🔑 key password access llave clave acceso
💬 chat messages conversation mensajes conversacion whatsapp discord
📧 email mail correo
📣 marketing ads announcement anuncio anuncios publicidad
📌 pin important fijado importante
⭐ star favorite favorites estrella favorito favoritos
❤️ love heart amor corazon
🔥 fire hot best fuego mejor
✨ sparkle new magic nuevo magia galia
🚀 launch rocket project lanzamiento cohete proyecto proyectos
🏆 trophy win award trofeo premio ganar
🎯 goal target meta objetivo
✅ done check ready listo hecho terminado
⏳ pending wait pendiente pendientes espera
📅 calendar date event calendario fecha evento
📈 chart stats growth grafica graficas estadisticas crecimiento
📊 chart data report datos reporte presentacion
💼 work job office business trabajo oficina negocio
🏢 company office empresa oficina
💰 money finance dinero finanzas ahorro
🏦 bank banco
🧾 receipt receipts invoice invoices recibo recibos factura facturas
💳 card payment payments tarjeta pago pagos
🛒 shopping cart buy compras carrito comprar
🛍️ shop store tienda compras
📦 package shipping order paquete envio pedido pedidos
📁 folder files carpeta archivos
🗂️ organize files references organizar referencias
📎 attachment clip adjunto referencia referencias
🔗 link links enlace enlaces
📍 place location map lugar ubicacion mapa
🗺️ map maps mapa mapas
✈️ travel trip flight viaje viajes vuelo
🏖️ beach vacation holiday playa vacaciones
🏠 home house casa hogar
🚗 car auto coche carro
🚲 bike bicicleta
🍳 cooking recipe recipes cocina receta recetas
🍕 food pizza comida
🍔 food burger comida hamburguesa
☕ coffee cafe
🎂 birthday cake cumpleaños pastel
🎁 gift present regalo regalos
🎉 party celebration fiesta celebracion
🎵 music song songs musica cancion canciones
🎧 audio headphones podcast musica audifonos
🎤 voice microphone voz microfono
🎸 guitar band guitarra banda
💪 gym exercise fitness ejercicio gimnasio
⚽ football soccer sport sports futbol deporte deportes
🏀 basketball baloncesto basquet
🩺 health doctor medical salud medico
💊 medicine pill medicina pastilla
👕 clothes fashion ropa moda
👨‍👩‍👧 family familia
👥 people team friends personas equipo amigos
🙂 smile me sonrisa personal
😂 memes meme funny lol gracioso risa
💀 skull dead calavera muerte
👻 ghost halloween fantasma
👽 alien extraterrestre
🐶 dog perro
🐱 cat gato
🐾 pet pets mascota mascotas animales
🐧 linux penguin pinguino
🐍 python snake serpiente
🦊 fox firefox zorro
🌱 plant nature planta plantas naturaleza
🌳 tree arbol bosque
🌸 flower flor flores
🌙 night moon noche luna
☀️ sun day sol dia
🌈 rainbow arcoiris
🌎 world earth geography mundo tierra geografia
🗣️ language english speak idioma ingles hablar
📰 news article noticias articulo
⚖️ law legal ley derecho
🧩 puzzle plugin rompecabezas extension
🎲 dice random dado azar
🃏 cards cartas
🧱 brick blocks build ladrillo bloques construir
🗡️ sword weapon espada arma
🛡️ shield defense escudo
🏰 castle castillo
💎 diamond gem diamante
🗑️ trash old basura viejo borrar
❓ question help duda dudas pregunta ayuda
        )"
        Loop Parse, text, "`n", "`r" {
            at := InStr(A_LoopField, " ")
            list.Push({emoji: Trim(SubStr(A_LoopField, 1, at - 1)), words: SubStr(A_LoopField, at)})
        }
        return list
    }
