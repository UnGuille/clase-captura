"""Pantalla real de una tarjeta propia en CI y mezcla de dos audios sintéticos.

Los AudioTrack de prueba no validan hardware WASAPI ni una reunión real.
"""
import argparse
import configparser
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import threading
import time
from unittest.mock import patch

parser=argparse.ArgumentParser()
for name in ("app","work","models","voice"):
    parser.add_argument("--"+name,type=Path,required=True)
args=parser.parse_args()
if os.environ.get("CI") != "true":
    raise RuntimeError("La pantalla sólo se prueba en el runner desechable.")
args.work.mkdir(parents=True)
os.environ["CLASE_CAPTURA_DATA"]=str(args.work/"datos")
os.environ["CLASE_CAPTURA_MODELS"]=str(args.models)
sys.path.insert(0,str(args.app))
sys.path.insert(0,str(Path(__file__).resolve().parent))
import motor
import numpy as np
import av
from integracion import verify_exports

window=args.work/"ventana.ini"
engine=args.app/"runtime"/"AutoHotkey64.exe"
card=subprocess.Popen([str(engine),"/ErrorStdOut",str(Path(__file__).with_name("tarjeta_pantalla.ahk")),str(window)],creationflags=subprocess.CREATE_NO_WINDOW)
try:
    deadline=time.monotonic()+15
    while not window.exists():
        if card.poll() is not None or time.monotonic()>deadline:
            raise AssertionError("No se mostró la tarjeta de prueba.")
        time.sleep(.1)
    geometry=configparser.ConfigParser()
    geometry.read(window,encoding="utf-16")
    cp=configparser.ConfigParser(interpolation=None)
    cp["trabajo"]={"action":"capture","output":str(args.work/"proyectos"),"project":"","source":"","audio":"both","screen":"1","fps":"15","limit":"1","x":geometry["ventana"]["x"],"y":geometry["ventana"]["y"],"width":geometry["ventana"]["w"],"height":geometry["ventana"]["h"]}
    request=args.work/"peticion.ini"
    with request.open("w",encoding="utf-16") as output:
        cp.write(output)
    class SyntheticTrack(threading.Thread):
        def __init__(self,kind,device_id,destination,stop,clock,note):
            super().__init__(daemon=True)
            self.kind,self.destination,self.stop=kind,destination,stop
            self.ready=threading.Event()
            self.clock,self.offset,self.connected,self.quiet,self.problem=clock,None,False,False,""
            self.error=None
            self.level=30
        def run(self):
            try:
                offset=self.clock.elapsed()
                source=["-stream_loop","-1","-i",str(args.voice)] if self.kind=="system" else ["-f","lavfi","-i","sine=frequency=930:sample_rate=48000","-af","volume=0.1"]
                subprocess.run([motor.ffmpeg(),"-v","error",*source,"-t","6","-ac","1","-ar","48000",str(self.destination)],check=True,creationflags=subprocess.CREATE_NO_WINDOW)
                self.offset,self.connected=offset,True
                self.ready.set()
                self.stop.wait(20)
            except Exception as exc:
                self.error=str(exc)
                self.ready.set()
    original_hash=hashlib.sha256(args.voice.read_bytes()).hexdigest()
    job=motor.Job(request)
    timer=threading.Timer(6,lambda: (args.work/"detener").touch())
    timer.start()
    try:
        with patch.object(motor,"AudioTrack",SyntheticTrack):
            motor.capture(job)
    finally:
        timer.cancel()
    assert job.values["state"]=="done",job.values
    folder=Path(job.values["project"])
    media=Path(job.values["source"])
    with av.open(str(media)) as video:
        assert {stream.type for stream in video.streams}=={"video","audio"}
        frames=list(video.decode(video=0))
    assert len(frames)>=40,len(frames)
    first=frames[min(15,len(frames)-1)].to_ndarray(format="rgb24")
    last=frames[-1].to_ndarray(format="rgb24")
    means=first.mean(axis=(0,1))
    assert means[2]-means[0]>20,"El video no corresponde a la tarjeta azul propia."
    assert np.abs(first.astype(float)-last.astype(float)).mean()>.05,"La tarjeta debe cambiar durante la grabación."
    raw=subprocess.check_output([motor.ffmpeg(),"-v","error","-i",str(media),"-vn","-ac","1","-ar","16000","-f","f32le","pipe:1"],creationflags=subprocess.CREATE_NO_WINDOW)
    assert float(np.sqrt(np.mean(np.frombuffer(raw,dtype="<f4")**2)))>.001
    assert all((folder/"_captura"/name).is_file() for name in ("system.wav","mic.wav","pantalla.mkv"))
    assert hashlib.sha256(args.voice.read_bytes()).hexdigest()==original_hash
    (args.work/"detener").unlink()
    job.args.update(project=str(folder),source=str(media),device="cpu",model="tiny",language="auto",vad="0")
    motor.transcribe(job)
    verify_exports(folder,expect_voice=False)
    text=(folder/"transcripcion.txt").read_text(encoding="utf-8").lower()
    assert any(word in text for word in ("meeting","project","client")),text
    report={"state":"done","video_frames":len(frames),"video_and_audio":True,"two_synthetic_tracks":True,"transcription":True,"wasapi_hardware_tested":False}
    (args.work/"resultado.json").write_text(json.dumps(report),encoding="utf-8")
    print(json.dumps(report),flush=True)
finally:
    if card.poll() is None:
        card.terminate()
    card.wait(timeout=10)
