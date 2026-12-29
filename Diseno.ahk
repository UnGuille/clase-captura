; Aspecto de Captura: colores de Galia Studio, íconos de Windows y piezas dibujadas con GDI+ (bordes suaves).
    ; Interruptor con la misma propiedad Value que una casilla.
    class Interruptor {
        __New(app,control) {
            this.app := app,this.control := control
        }
        Value {
            get => this.app.buttons[this.control.Hwnd].on
            set {
                data := this.app.buttons[this.control.Hwnd]
                if data.on != (value ? 1 : 0)
                    data.on := value ? 1 : 0,this.app.PaintButton(this.control,data.text)
            }
        }
        Enabled {
            get => this.control.Enabled
            set => this.app.Enable(this.control,value)
        }
    }

    StartGraphics() {
        DllCall("LoadLibrary","str","gdiplus")
        input := Buffer(24,0),NumPut("uint",1,input),token := 0
        if DllCall("gdiplus\GdiplusStartup","ptr*",&token,"ptr",input,"ptr",0)
            throw Error("Windows no pudo preparar el dibujo de la interfaz.")
        this.graphicsToken := token,this.families := Map(),this.fontCache := Map()
        ; Windows 11 trae Fluent; Windows 10, MDL2. Los códigos usados existen en las dos.
        this.iconFont := this.Family("Segoe Fluent Icons") ? "Segoe Fluent Icons" : "Segoe MDL2 Assets"
        this.glyphs := Map("mic",0xE720,"folder",0xE838,"clock",0xE81C,"settings",0xE713,"minimize",0xE921,"arrow",0xE72A,
            "stop",0xE71A,"speaker",0xE767,"screen",0xE7F4,"text",0xE8A5,"copy",0xE8C8,"play",0xE768,"save",0xE74E,"spark",0xE945,
            "notes",0xE70B,"check",0xE73E,"trash",0xE74D,"rename",0xE8AC,"refresh",0xE72C,"download",0xE896,"close",0xE711,
            "warning",0xE7BA,"region",0xE7A8,"full",0xE740,"down",0xE70D,"up",0xE70E,"restore",0xE7A7,"book",0xE82D,
            "leaf",0xE8BE,"gauge",0xEC49,"bolt",0xE945,"cpu",0xE950,"memory",0xE964,"globe",0xE774,"game",0xE7FC,"plug",0xEBB5,"next",0xE76C,"list",0xE8FD,"wait",0xE823,"keyboard",0xE765,"pin",0xE718,"add",0xE710,"minus",0xE738,"palette",0xE790)
    }

    Family(name) {
        if !this.families.Has(name) {
            family := 0
            DllCall("gdiplus\GdipCreateFontFamilyFromName","wstr",name,"ptr",0,"ptr*",&family)
            this.families[name] := family
        }
        return this.families[name]
    }

    Font(name,size) {
        key := name "|" Round(size,1)
        if !this.fontCache.Has(key) {
            font := 0,family := this.Family(name)
            if !family
                family := this.Family("Segoe UI")
            DllCall("gdiplus\GdipCreateFont","ptr",family,"float",size,"int",0,"int",2,"ptr*",&font)
            this.fontCache[key] := font
        }
        return this.fontCache[key]
    }

    Canvas(width,height,back) {
        s := A_ScreenDPI/96,w := Max(1,Round(width*s)),h := Max(1,Round(height*s))
        screen := DllCall("GetDC","ptr",0,"ptr"),dc := DllCall("CreateCompatibleDC","ptr",screen,"ptr")
        bitmap := DllCall("CreateCompatibleBitmap","ptr",screen,"int",w,"int",h,"ptr")
        DllCall("ReleaseDC","ptr",0,"ptr",screen)
        old := DllCall("SelectObject","ptr",dc,"ptr",bitmap,"ptr")
        brush := DllCall("CreateSolidBrush","uint",this.Color(back),"ptr")
        rect := Buffer(16,0),NumPut("int",w,"int",h,rect,8)
        DllCall("FillRect","ptr",dc,"ptr",rect,"ptr",brush),DllCall("DeleteObject","ptr",brush)
        graphics := 0
        DllCall("gdiplus\GdipCreateFromHDC","ptr",dc,"ptr*",&graphics)
        DllCall("gdiplus\GdipSetSmoothingMode","ptr",graphics,"int",4)
        DllCall("gdiplus\GdipSetTextRenderingHint","ptr",graphics,"int",4)
        ; Todo se dibuja en unidades de 96 ppp y se amplía según la pantalla.
        DllCall("gdiplus\GdipScaleWorldTransform","ptr",graphics,"float",s,"float",s,"int",0)
        return {dc:dc,bitmap:bitmap,old:old,g:graphics,w:width,h:height}
    }

    Show(canvas,control) {
        DllCall("gdiplus\GdipDeleteGraphics","ptr",canvas.g)
        DllCall("SelectObject","ptr",canvas.dc,"ptr",canvas.old),DllCall("DeleteDC","ptr",canvas.dc)
        previous := SendMessage(0x172,0,canvas.bitmap,control)
        if previous
            DllCall("DeleteObject","ptr",previous)
        ; Windows puede quedarse con una copia propia: entonces la nuestra ya no hace falta.
        if SendMessage(0x173,0,0,control) != canvas.bitmap
            DllCall("DeleteObject","ptr",canvas.bitmap)
    }

    Box(canvas,x,y,w,h,radius,color,alpha := 255) {
        path := 0,brush := 0,d := Min(radius*2,w,h)
        DllCall("gdiplus\GdipCreatePath","int",0,"ptr*",&path)
        if d < 1
            DllCall("gdiplus\GdipAddPathRectangle","ptr",path,"float",x,"float",y,"float",w,"float",h)
        else {
            for corner in [[x,y,180],[x+w-d,y,270],[x+w-d,y+h-d,0],[x,y+h-d,90]]
                DllCall("gdiplus\GdipAddPathArc","ptr",path,"float",corner[1],"float",corner[2],"float",d,"float",d,"float",corner[3],"float",90)
            DllCall("gdiplus\GdipClosePathFigure","ptr",path)
        }
        DllCall("gdiplus\GdipCreateSolidFill","uint",(alpha << 24) | Integer("0x" color),"ptr*",&brush)
        DllCall("gdiplus\GdipFillPath","ptr",canvas.g,"ptr",brush,"ptr",path)
        DllCall("gdiplus\GdipDeleteBrush","ptr",brush),DllCall("gdiplus\GdipDeletePath","ptr",path)
    }

    ; align: 0 izquierda, 1 centro, 2 derecha. Siempre centrado en vertical.
    Write(canvas,text,x,y,w,h,size,color,align := 0,font := "Segoe UI",wrap := false) {
        if text = "" || w <= 0
            return
        format := 0,brush := 0,rect := Buffer(16)
        NumPut("float",x,"float",y,"float",w,"float",h,rect)
        DllCall("gdiplus\GdipCreateStringFormat","int",wrap ? 0 : 0x1000,"int",0,"ptr*",&format)
        DllCall("gdiplus\GdipSetStringFormatAlign","ptr",format,"int",align)
        DllCall("gdiplus\GdipSetStringFormatLineAlign","ptr",format,"int",1)
        DllCall("gdiplus\GdipSetStringFormatTrimming","ptr",format,"int",3)
        DllCall("gdiplus\GdipCreateSolidFill","uint",0xFF000000 | Integer("0x" color),"ptr*",&brush)
        DllCall("gdiplus\GdipDrawString","ptr",canvas.g,"wstr",text,"int",-1,"ptr",this.Font(font,size),"ptr",rect,"ptr",format,"ptr",brush)
        DllCall("gdiplus\GdipDeleteBrush","ptr",brush),DllCall("gdiplus\GdipDeleteStringFormat","ptr",format)
    }

    TextWidth(canvas,text,size,font := "Segoe UI") {
        rect := Buffer(16,0),bounds := Buffer(16,0),NumPut("float",4000,"float",200,rect,8)
        DllCall("gdiplus\GdipMeasureString","ptr",canvas.g,"wstr",text,"int",-1,"ptr",this.Font(font,size),"ptr",rect,"ptr",0,"ptr",bounds,"ptr",0,"ptr",0)
        return NumGet(bounds,8,"float")
    }

    Glyph(canvas,name,x,y,size,color) {
        ; El recuadro es mayor que el ícono para que GDI+ no lo recorte.
        if this.glyphs.Has(name)
            this.Write(canvas,Chr(this.glyphs[name]),x-size,y-size+size*.09,size*2,size*2,size,color,1,this.iconFont)
    }

    Enable(control,value) {
        value := value ? 1 : 0
        if control.Enabled = value
            return
        control.Enabled := value
        if this.buttons.Has(control.Hwnd)
            this.PaintButton(control,this.buttons[control.Hwnd].text)
    }

    Button(g,text,icon,x,y,width,height,callback,color := "272727",kind := "button",detail := "") {
        control := g.AddText(Format("x{} y{} w{} h{} +0xE +0x100",x,y,width,height))
        this.buttons[control.Hwnd] := {text:text,icon:icon,width:width,height:height,color:color,gui:g.Hwnd,control:control,hint:"",
            kind:kind,detail:detail,on:0,back:"0F0F0F",item:0,key:"",percent:0,value:"",hints:[],vertical:false,labels:0,items:[],cols:0,row:0,top:0,sel:0,hot:0,pinned:false}
        this.PaintButton(control,text)
        if callback
            control.OnEvent("Click",callback)
        return control
    }

    Card(g,title,detail,icon,x,y,width,height,callback,color := "212121") {
        return this.Button(g,title,icon,x,y,width,height,callback,color,"card",detail)
    }

    Switch(g,title,detail,icon,x,y,width,height,value,changed := 0) {
        control := this.Button(g,title,icon,x,y,width,height,0,"212121","switch",detail)
        toggle := ClaseCaptura.Interruptor(this,control)
        toggle.Value := value
        flip := (*) => (toggle.Value := !toggle.Value,changed ? changed() : 0)
        control.OnEvent("Click",flip),control.OnEvent("DoubleClick",flip)
        return toggle
    }

    PaintButton(control,text) {
        d := this.buttons[control.Hwnd],d.text := text
        c := this.Canvas(d.width,d.height,d.back)
        hover := this.hovered = control.Hwnd && control.Enabled
        fill := !hover ? d.color : d.color = "FF0033" ? "E6002E" : d.color = "0F0F0F" ? "272727" : d.color = "212121" ? "2B2B2B" : d.color = "181818" ? "212121" : "3F3F3F"
        ink := control.Enabled ? "F1F1F1" : "717171",soft := control.Enabled ? "AAAAAA" : "5A5A5A"
        if !control.Enabled
            fill := d.color = "0F0F0F" ? d.color : "1C1C1C"
        w := d.width,h := d.height
        switch d.kind {
            case "card":
                this.Box(c,0,0,w,h,12,fill)
                red := d.color = "FF0033"
                this.Glyph(c,d.icon,w/2,h/2-20,28,ink)
                this.Write(c,text,6,h/2+2,w-12,22,14.5,ink,1,"Segoe UI Semibold")
                this.Write(c,d.detail,6,h/2+22,w-12,18,11.5,red && control.Enabled ? "FFE1E7" : soft,1)
            case "switch":
                this.Box(c,0,0,w,h,12,fill)
                this.Glyph(c,d.icon,30,h/2,20,d.on ? ink : soft)
                room := w-122
                if d.detail = ""
                    this.Write(c,text,54,0,room,h,13,ink)
                else {
                    this.Write(c,text,54,h/2-20,room,20,13.5,ink,0,"Segoe UI Semibold")
                    this.Write(c,d.detail,54,h/2,room,18,11.5,soft)
                }
                this.Box(c,w-54,h/2-11,40,22,11,d.on ? "3EA6FF" : "3F3F3F")
                this.Box(c,d.on ? w-34 : w-51,h/2-8,16,16,8,d.on ? "0F0F0F" : "AAAAAA")
            case "steps": this.PaintSteps(c,Integer(text))
            case "live": this.PaintLive(c)
            case "tips": this.PaintTips(c)
            case "keys": this.PaintKeys(c,d)
            case "folders": this.PaintFolders(c,d)
            case "emojis": this.PaintEmojis(c,d)
            case "colors": this.PaintColors(c)
            case "tile": this.PaintTile(c,text,0,0,h)
            case "folderchip": this.PaintChip(c,d,text)
            case "strip": this.PaintProgress(c,this.stripView,fill,true)
            case "row":
                if IsObject(d.item)
                    this.PaintProgress(c,d.item,fill,d.item.state != "active" && d.item.state != "waiting")
            case "chip":
                this.Box(c,0,0,w,h,12,fill)
                this.Glyph(c,d.icon,26,h/2,20,d.on ? "3EA6FF" : "8A8A8A")
                this.Write(c,text,48,h/2-19,w-52,20,13,ink,0,"Segoe UI Semibold")
                this.Write(c,d.detail,48,h/2,w-52,18,11.5,soft)
            case "choice":
                ; Elegida: borde azul y palomita. Se distingue sin leer.
                this.Box(c,0,0,w,h,12,d.on ? "3EA6FF" : fill)
                if d.on
                    this.Box(c,2,2,w-4,h-4,10,"16344B"),this.Glyph(c,"check",w-18,18,13,"3EA6FF")
                this.Glyph(c,d.icon,w/2,h/2-20,28,d.on ? "3EA6FF" : ink)
                this.Write(c,text,6,h/2+4,w-12,22,14.5,ink,1,"Segoe UI Semibold")
                this.Write(c,d.detail,6,h/2+24,w-12,18,11.5,d.on ? "C5E4FF" : soft,1)
            case "meter":
                tone := d.on ? "3EA6FF" : "FFB74D"
                this.Glyph(c,d.icon,12,h/2,18,tone)
                this.Write(c,text,32,4,w-32,18,12,soft),this.Write(c,d.value,32,4,w-32,18,12,ink,2,"Segoe UI Semibold")
                this.Box(c,32,28,w-32,6,3,"303030"),this.Box(c,32,28,Max(6,(w-32)*Min(100,d.percent)/100),6,3,tone)
            default:
                if fill != d.back
                    this.Box(c,0,0,w,h,Min(h/2,20),fill)
                if text = ""
                    this.Glyph(c,d.icon,w/2,h/2,Min(16,h*.6),ink)
                else {
                    size := h < 32 ? 12 : 13,name := d.color = "FF0033" ? "Segoe UI Semibold" : "Segoe UI"
                    long := Min(this.TextWidth(c,text,size,name)+2,w-(d.icon = "" ? 12 : 40)),lead := d.icon = "" ? 0 : 24
                    start := (w-long-lead)/2
                    if d.icon != ""
                        this.Glyph(c,d.icon,start+8,h/2,15,ink)
                    this.Write(c,text,start+lead,0,long,h,size,ink,1,name)
                }
        }
        this.Show(c,control)
    }

    ; Anillo de avance: se llena en el sentido del reloj desde arriba.
    Ring(c,x,y,radius,thick,percent,color) {
        for part in [[360,"303030"],[Min(359.9,3.6*percent),color]] {
            if part[1] <= 0
                continue
            pen := 0
            DllCall("gdiplus\GdipCreatePen1","uint",0xFF000000 | Integer("0x" part[2]),"float",thick,"int",2,"ptr*",&pen)
            DllCall("gdiplus\GdipSetPenLineCap197819","ptr",pen,"int",2,"int",2,"int",0)
            DllCall("gdiplus\GdipDrawArc","ptr",c.g,"ptr",pen,"float",x-radius,"float",y-radius,"float",radius*2,"float",radius*2,"float",-90,"float",part[1])
            DllCall("gdiplus\GdipDeletePen","ptr",pen)
        }
    }

    ; Un audio que pasa a texto: anillo con el porcentaje, nombre y qué falta.
    PaintProgress(c,item,fill,open) {
        w := c.w,h := c.h,x := 32,y := h/2
        this.Box(c,0,0,w,h,12,fill)
        switch item.state {
            case "active":
                this.Ring(c,x,y,18,3.5,Max(0,item.percent),"3EA6FF")
                if item.percent < 0
                    this.Glyph(c,"text",x,y,14,"AAAAAA")
                else
                    this.Write(c,item.percent "%",x-20,y-10,40,20,11,"F1F1F1",1,"Segoe UI Semibold")
            case "done": this.Box(c,x-17,y-17,34,34,17,"16344B"),this.Glyph(c,"check",x,y,15,"3EA6FF")
            case "error": this.Box(c,x-17,y-17,34,34,17,"3A2D16"),this.Glyph(c,"warning",x,y,15,"FFB74D")
            default: this.Box(c,x-17,y-17,34,34,17,"272727"),this.Glyph(c,item.state = "cancelled" ? "stop" : "wait",x,y,14,"AAAAAA")
        }
        detail := item.state = "active" ? item.detail : item.state = "waiting" ? (item.detail != "" ? item.detail : "Espera su turno")
            : item.state = "done" ? (item.detail != "" ? item.detail : "Listo · pulsa para leerlo")
            : item.state = "error" ? (item.detail != "" ? item.detail : "No se pudo · pulsa para resolverlo") : "Detenido · lo avanzado está guardado"
        room := w-64-(open ? 34 : 12)
        this.Write(c,item.title,62,y-20,room,20,13.5,"F1F1F1",0,"Segoe UI Semibold")
        this.Write(c,detail,62,y,room,18,12,item.state = "error" ? "FFB74D" : "AAAAAA")
        if open
            this.Glyph(c,"next",w-20,y,12,"8A8A8A")
    }

    ; Los tres pasos de siempre: el actual resalta y los anteriores llevan palomita.
    PaintSteps(c,current) {
        names := ["Graba o abre","Pásalo a texto","Lee y comparte"],icons := ["mic","text","book"],col := c.w/3
        for i,name in names {
            x := col*(i-.5),done := i < current,now := i = current
            if i < 3
                this.Box(c,x+22,15,col-44,2,1,done ? "3EA6FF" : "303030")
            this.Box(c,x-15,1,30,30,15,now ? "F1F1F1" : done ? "16344B" : "212121")
            this.Glyph(c,done ? "check" : icons[i],x,16,14,now ? "0F0F0F" : done ? "3EA6FF" : "717171")
            this.Write(c,name,x-col/2,34,col,18,11.5,now ? "F1F1F1" : "8A8A8A",1,now ? "Segoe UI Semibold" : "Segoe UI")
        }
    }

    ; Panel grande mientras se graba o se procesa.
    PaintLive(c) {
        v := this.live,w := c.w,h := c.h
        this.Box(c,0,0,w,h,12,"181818")
        if h < 150 {
            this.PaintLiveCompact(c,v)
            return
        }
        if v.mode = "recording" {
            wide := this.TextWidth(c,"Grabando",12.5)
            this.Box(c,(w-wide)/2-12,21,9,9,4.5,"FF0033")
            this.Write(c,"Grabando",(w-wide)/2+4,15,wide+4,20,12.5,"AAAAAA")
            this.Write(c,v.time,0,36,w,58,44,"F1F1F1",1,"Segoe UI Semibold")
            meters := []
            if v.system >= 0
                meters.Push(["speaker",v.system,"Reunión"])
            if v.mic >= 0
                meters.Push(["mic",v.mic,"Tu voz"])
            for i,item in meters {
                col := (w-32)/meters.Length,x := 16+(i-1)*col+8,bar := col-44
                this.Glyph(c,item[1],x+8,h-34,16,item[2] > 0 ? "F1F1F1" : "717171")
                this.Write(c,item[3],x+22,h-50,bar,18,11.5,"AAAAAA")
                this.Box(c,x+26,h-28,bar,6,3,"303030")
                if item[2] > 0
                    this.Box(c,x+26,h-28,Max(6,bar*Min(1,Sqrt(item[2]/60))),6,3,"3EA6FF")
            }
            return
        }
        this.Write(c,v.progress >= 0 ? v.progress " %" : "Preparando…",0,22,w,54,v.progress >= 0 ? 40 : 24,"F1F1F1",1,"Segoe UI Semibold")
        this.Box(c,24,h-66,w-48,6,3,"303030")
        if v.progress > 0
            this.Box(c,24,h-66,Max(6,(w-48)*Min(100,v.progress)/100),6,3,"FF0033")
        this.Write(c,v.eta,16,h-48,w-32,20,12.5,"AAAAAA",1)
    }

    ; La misma información en menos alto, para dejar sitio a lo que pasa a texto.
    PaintLiveCompact(c,v) {
        w := c.w,h := c.h
        if v.mode != "recording" {
            this.Write(c,v.progress >= 0 ? v.progress " %" : "Un momento…",0,14,w,34,24,"F1F1F1",1,"Segoe UI Semibold")
            this.Box(c,24,58,w-48,6,3,"303030")
            if v.progress > 0
                this.Box(c,24,58,Max(6,(w-48)*Min(100,v.progress)/100),6,3,"FF0033")
            this.Write(c,v.eta,16,72,w-32,20,12.5,"AAAAAA",1)
            return
        }
        this.Box(c,20,22,9,9,4.5,"FF0033"),this.Write(c,"Grabando",36,16,120,20,12.5,"AAAAAA")
        this.Write(c,v.time,16,40,w/2,46,32,"F1F1F1",0,"Segoe UI Semibold")
        left := w/2+24,bar := w-left-42,row := v.system >= 0 && v.mic >= 0 ? 20 : 41
        for item in [["speaker",v.system,"Reunión"],["mic",v.mic,"Tu voz"]] {
            if item[2] < 0
                continue
            this.Glyph(c,item[1],left+8,row+11,16,item[2] > 0 ? "F1F1F1" : "717171")
            this.Write(c,item[3],left+22,row-6,bar,18,11.5,"AAAAAA"),this.Box(c,left+26,row+15,bar,6,3,"303030")
            if item[2] > 0
                this.Box(c,left+26,row+15,Max(6,bar*Min(1,Sqrt(item[2]/60))),6,3,"3EA6FF")
            row += 42
        }
    }

    EtaText(seconds,elapsed) {
        if seconds < 0
            return "Calculando cuánto falta…"
        if seconds < 60
            return "Falta menos de un minuto"
        minutes := Ceil(seconds/60)
        return minutes < 60 ? "Faltan unos " minutes " min" : "Faltan unos " Floor(minutes/60) " h " Mod(minutes,60) " min"
    }

    ; Micrófono del borde. Al grabar se ensancha: muestra el tiempo y un botón para detener.
    PaintMic(state,text := "",texting := "") {
        key := state "|" text "|" texting
        if this.micState = key
            return
        this.micState := key
        width := text = "" ? 40 : state != "recording" ? 96 : texting = "" ? 144 : 214
        if width != this.bubbleWidth {
            this.bubbleWidth := width,this.mic.Move(0,0,width,40)
            if this.iconReady && this.folded
                this.ShowIcon()
        }
        c := this.Canvas(width,40,"212121")
        if state = "recording" && text != "" {
            this.Box(c,14,15,10,10,5,"FF0033")
            this.Write(c,text,30,0,70,40,14,"F1F1F1",0,"Segoe UI Semibold")
            if texting != ""
                this.Box(c,104,12,1,16,0,"3F3F3F"),this.Glyph(c,"text",120,20,14,"3EA6FF"),this.Write(c,texting,130,0,48,40,12.5,"AAAAAA",0,"Segoe UI Semibold")
            this.Box(c,width-34,6,28,28,14,"FF0033"),this.Box(c,width-25,15,10,10,2,"FFFFFF")
        } else {
            this.Glyph(c,text = "" ? "mic" : "text",20,20,18,"F1F1F1")
            if text != ""
                this.Write(c,text,36,0,width-42,40,13.5,"F1F1F1",1,"Segoe UI Semibold")
            else if state != "idle"
                this.Box(c,27,27,8,8,4,state = "recording" ? "FF0033" : "3EA6FF")
        }
        this.Show(c,this.mic)
    }
