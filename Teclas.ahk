; Teclas a la vista: mismas teclas en relieve del Mostrador de Teclas de UnGuille (se hunden y se encienden al pulsarlas).
    InitKeys() {
        this.keysWindow := 0,this.keyStrips := [],this.keyPulse := Map(),this.keysLit := ""
        this.keyWatcher := ObjBindMethod(this,"WatchKeys")
        for item in [["main","^o",(*) => this.Importar()],["main","^f",(*) => this.ShowSessions()],
            ["sessionsWindow","F2",(*) => this.HistoryRename()],
            ["sessionsWindow","F3",(*) => this.HistoryFolder()],
            ["review","^s",(*) => this.SaveReview()],["review","^Space",(*) => this.Listen()],
            ["pickerWindow","Enter",(*) => this.PickerAccept()],["pickerWindow","F2",(*) => this.PickerStyle()],
            ["pickerWindow","Up",(*) => this.PickerMove(-2)],["pickerWindow","Down",(*) => this.PickerMove(2)]] {
            HotIf(ObjBindMethod(this,"KeysFor",item[1]))
            Hotkey(item[2],item[3])
        }
        ; Con la lista de filtros abierta, Entrar sólo elige el filtro.
        HotIf((*) => this.KeysFor("sessionsWindow") && this.sessionsWindow.FocusedCtrl != this.historyFilter)
        Hotkey("Enter",(*) => this.HistoryOpen())
        ; Con el buscador vacío, las flechas recorren también la segunda columna.
        HotIf((*) => this.KeysFor("pickerWindow") && this.pickerSearch.Value = "")
        Hotkey("Left",(*) => this.PickerMove(-1)),Hotkey("Right",(*) => this.PickerMove(1))
        ; Suprimir sigue borrando letras en el buscador.
        HotIf((*) => this.KeysFor("sessionsWindow") && this.sessionsWindow.FocusedCtrl = this.historyList)
        Hotkey("Delete",(*) => this.HistoryDelete())
        HotIf((*) => this.KeysFor("main") || this.KeysFor("sessionsWindow") || this.KeysFor("review"))
        Hotkey("F1",(*) => this.ShowKeys())
        HotIf()
    }

    KeysFor(name,*) {
        return IsObject(this.%name%) && WinActive("ahk_id " this.%name%.Hwnd) != 0
    }

    KeysHeight() {
        return this.cfg["keys"] = "1" ? 34 : 0
    }

    ; hints: [[["Ctrl","Alt","F9"],"Grabar"],…]
    KeyStrip(g,x,y,width,height,hints,vertical := false) {
        control := this.Button(g,"","",x,y,width,height,vertical ? 0 : (*) => this.ShowKeys(),"0F0F0F","keys")
        data := this.buttons[control.Hwnd],data.hints := hints,data.vertical := vertical
        this.keyStrips.Push(control),this.PaintButton(control,"")
        if !vertical
            data.hint := "Ver todas las teclas"
        return control
    }

    SetHints(control,hints) {
        key := ""
        for hint in hints
            key .= hint[1][hint[1].Length] hint[2] "|"
        data := this.buttons[control.Hwnd]
        if data.key != key
            data.key := key,data.hints := hints,this.PaintButton(control,"")
    }

    ; Las teclas se encienden también cuando la persona las pulsa de verdad.
    WatchKeys() {
        static names := Map("Ctrl","Ctrl","Alt","Alt","Esc","Escape","Supr","Delete","Espacio","Space")
        shown := [],wanted := Map()
        for control in this.keyStrips
            if DllCall("IsWindowVisible","ptr",control.Hwnd) {
                shown.Push(control)
                for hint in this.buttons[control.Hwnd].hints
                    for name in hint[1]
                        wanted[name] := true
            }
        if !shown.Length {
            SetTimer(this.keyWatcher,0)
            return
        }
        lit := ""
        for name in wanted {
            ; También las del teclado en pantalla y las que reasigna otro programa.
            if GetKeyState(names.Get(name,name),"P") || GetKeyState(names.Get(name,name))
                this.keyPulse[name] := A_TickCount
            if this.KeyLit(name)
                lit .= name "|"
        }
        if lit = this.keysLit
            return
        this.keysLit := lit
        for control in shown
            this.PaintButton(control,"")
    }

    ; Un toque rápido también alcanza a verse.
    KeyLit(name) {
        return this.keyPulse.Has(name) && A_TickCount-this.keyPulse[name] < 180
    }

    KeyWidth(c,name,height) {
        return Max(height,Round(this.TextWidth(c,name,height*.5,"Segoe UI Semibold")+height*.5))
    }

    KeyCap(c,name,x,y,height) {
        width := this.KeyWidth(c,name,height),lit := this.KeyLit(name),depth := Max(2,Round(height*.14)),radius := height*.2
        modifier := name = "Ctrl" || name = "Alt"
        tone := !lit ? ["181818","414141","272727","D6D6D6"] : modifier ? ["781F2E","FF6B7D","FF334D","FFFFFF"] : ["735621","FFE1A0","FFC857","181818"]
        top := lit ? y+depth : y
        this.Box(c,x,y+depth,width,height,radius,tone[1])
        this.Box(c,x,top,width,height,radius,tone[2]),this.Box(c,x+1,top+1,width-2,height-2,radius-1,tone[3])
        this.Write(c,name,x-4,top-1,width+8,height,height*.5,tone[4],1,"Segoe UI Semibold")
        return width
    }

    HintWidth(c,hint,height) {
        total := this.TextWidth(c,hint[2],12)+4
        for name in hint[1]
            total += this.KeyWidth(c,name,height)+3
        return total
    }

    PaintKeys(c,d) {
        if d.vertical {
            size := 24,row := 36
            for i,hint in d.hints {
                x := 1,y := (i-1)*row+4
                for name in hint[1]
                    x += this.KeyCap(c,name,x,y,size)+4
                this.Write(c,hint[2],d.labels,y-1,c.w-d.labels,size+2,13,"AAAAAA")
            }
            return
        }
        size := 18,shown := d.hints.Clone()
        ; Si no caben, se queda la primera y la última: la acción y «más».
        Loop {
            total := 0
            for hint in shown
                total += this.HintWidth(c,hint,size)
            if total+12*(shown.Length-1) <= c.w || shown.Length < 3
                break
            shown.RemoveAt(shown.Length-1)
        }
        gap := shown.Length > 1 ? Min(22,(c.w-total)/(shown.Length-1)) : 0,x := 1,y := (c.h-size-3)/2
        for hint in shown {
            for name in hint[1]
                x += this.KeyCap(c,name,x,y,size)+3
            this.Write(c,hint[2],x+1,y-1,this.TextWidth(c,hint[2],12)+4,size+2,12,"8A8A8A")
            x += this.TextWidth(c,hint[2],12)+1+gap
        }
    }

    MainHints() {
        recording := IsObject(this.job) && this.job.action = "capture"
        return [[["Ctrl","Alt","F9"],recording ? "Detener" : "Grabar"],[["Ctrl","Alt","F10"],"Ocultar"],[["F1"],"Más"]]
    }

    ShowKeys() {
        if this.folded
            this.ShowMain()
        if IsObject(this.keysWindow) {
            this.Reveal(this.keysWindow)
            return
        }
        g := Gui("+AlwaysOnTop -MaximizeBox +Owner" this.main.Hwnd,"Teclas · Captura")
        this.keysWindow := g,this.Dark(g)
        g.AddText("x20 y18 w600 h30","Teclas útiles").SetFont("s16 bold")
        g.AddText("x20 y50 w600 h22 cAAAAAA","Púlsalas y verás cómo se encienden. Todo se puede hacer también con el mouse.")
        for part in [[20,88,"En cualquier programa",124,[[["Ctrl","Alt","F9"],"Grabar o detener"],[["Ctrl","Alt","F10"],"Ocultar o mostrar"],[["Ctrl","Alt","F11"],"Traer al centro"]]],
            [340,88,"En tus sesiones",60,[[["Enter"],"Abrir"],[["F2"],"Cambiar el nombre"],[["F3"],"Elegir carpeta"],[["Supr"],"Eliminar"]]],
            [20,240,"En el panel",124,[[["Ctrl","O"],"Abrir un audio o video"],[["Ctrl","F"],"Buscar tus sesiones"],[["Esc"],"Ocultar"]]],
            [340,276,"Al leer el texto",116,[[["Ctrl","S"],"Guardar"],[["Ctrl","Espacio"],"Escuchar la frase"]]]] {
            g.AddText(Format("x{} y{} w290 h22",part[1],part[2]),part[3]).SetFont("bold")
            strip := this.KeyStrip(g,part[1],part[2]+26,300,part[5].Length*36,part[5],true)
            this.buttons[strip.Hwnd].labels := part[4],this.PaintButton(strip,"")
        }
        this.keysSwitch := this.Switch(g,"Mostrar las teclas en las ventanas","","keyboard",20,390,620,44,this.cfg["keys"],(*) => this.ToggleKeys(this.keysSwitch.Value))
        g.OnEvent("Close",(*) => g.Hide()),g.OnEvent("Escape",(*) => g.Hide())
        this.Reveal(g,"w660 h452")
    }

    ToggleKeys(on) {
        on := on ? "1" : "0"
        if this.cfg["keys"] = on
            return
        before := this.KeysHeight(),this.cfg["keys"] := on,this.Persist()
        ; El panel crece o se encoge justo lo que ocupan: nada más se mueve.
        this.sizes["main"].h += this.KeysHeight()-before
        this.main.Opt("+MinSize360x" 430+this.KeysHeight())
        if !this.folded
            this.main.Show("NoActivate w" this.sizes["main"].w " h" this.sizes["main"].h)
        this.mainKeys.Visible := on = "1"
        for item in [["sessionsWindow","historyKeys"],["review","reviewKeys"]] {
            name := item[1],strip := item[2]
            if IsObject(this.%name%) {
                this.%strip%.Visible := on = "1"
                this.%name%.GetClientPos(,,&w,&h)
                if name = "review"
                    this.ResizeReview(0,w,h)
                else
                    this.ResizeHistory(0,w,h)
            }
        }
        if IsObject(this.keysWindow)
            this.keysSwitch.Value := on
        SetTimer(this.keyWatcher,60)
    }
