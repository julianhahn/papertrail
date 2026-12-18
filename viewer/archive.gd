extends Node3D

var files=[]
var drawer=Node3D.new()
const TRAVEL=2.34
const OPEN_TIME=.44
var filing=false
var elapsed=0.0
var cursor=0
var beat=0.0
var duration=.36
var rustle=AudioStreamPlayer.new()
var searching=false
var startup_audio=true

func build(d):
 position=Vector3(9.12,-.91,-1.47)
 scale=Vector3.ONE*.78
 var enamel=d.solid("375453")
 var edge=d.solid("65807a")
 var recess=d.solid("192f31")
 var brass=d.solid("d5ab64")
 var paper=d.solid("f8e6bd")
 var ink=d.solid("463224")
 # The upper bay is hollow so the files clear the cabinet when it shuts.
 d.part(self,Vector3(0,-2.39,0),Vector3(2.69,4.82,2.52),recess)
 for side in [-1,1]:
  d.part(self,Vector3(side*1.30,-1.51,0),Vector3(.1,6.56,2.55),enamel)
 d.part(self,Vector3(0,.91,-1.22),Vector3(2.6,1.82,.1),recess)
 d.part(self,Vector3(0,1.83,0),Vector3(2.76,.12,2.62),edge)
 d.part(self,Vector3(0,1.90,0),Vector3(2.66,.025,2.52),enamel)
 d.part(self,Vector3(0,1.92,.1),Vector3(1.93,.035,.68),brass)
 d.part(self,Vector3(0,1.945,.1),Vector3(1.81,.02,.56),paper)
 d.caption(self,"Pull requests",0,.1,206,"39271b",1950,1,true)
 get_child(-1).position.y=1.96
 add_child(drawer)
 d.part(drawer,Vector3(0,.04,0),Vector3(2.42,.08,2.45),recess)
 d.part(drawer,Vector3(0,.55,-1.08),Vector3(2.36,1.1,.07),enamel)
 for side in [-1,1]:
  d.part(drawer,Vector3(side*1.16,.5,0),Vector3(.09,1.,2.45),enamel)
  d.part(drawer,Vector3(side*1.16,1.,0),Vector3(.1,.04,2.45),brass)
  d.part(drawer,Vector3(side*1.215,.38,0),Vector3(.025,.12,2.45),edge)
 for i in 3:
  var face=Node3D.new()
  (drawer if i==0 else self).add_child(face)
  face.position=Vector3(0,.89-i*1.86,1.29)
  d.part(face,Vector3.ZERO,Vector3(2.53,1.78,.11),enamel)
  d.part(face,Vector3(0,.86,.06),Vector3(2.48,.04,.025),edge)
  d.part(face,Vector3(0,.32,.08),Vector3(1.52,.47,.06),brass)
  d.part(face,Vector3(0,.32,.12),Vector3(1.39,.35,.025),paper)
  lettering(d,face,["Pull requests","Reviews","Archive"][i],Vector3(0,.32,.14),161)
  for side in [-1,1]:
   d.part(face,Vector3(side*.48,-.22,.19),Vector3(.11,.12,.27),brass)
  d.part(face,Vector3(0,-.22,.32),Vector3(1.07,.12,.12),ink)
  d.part(face,Vector3(0,-.15,.32),Vector3(1.07,.025,.12),brass)
 var labels=["A–D","E–H","I–L","M–P","Q–T","U–Z"]
 for i in 18:
  var f=Node3D.new()
  drawer.add_child(f)
  files.append(f)
  f.position=Vector3(.013*sin(i),.105,-.70+i*.082)
  f.rotation.z=.014*cos(i*4.)
  var card=d.solid(["cb9764","97a488","e4bb83","b47557","cab887"][i%5])
  var h=1.27+.04*sin(i*8.)
  d.part(f,Vector3(0,h*.5,0),Vector3(2.09,h,.04),card)
  d.part(f,Vector3(0,h-.03,.025),Vector3(2.02,.025,.015),paper)
  if i%3==0:
   var x=-.77+(i/3%3)*.74
   d.part(f,Vector3(x,h+.09,0),Vector3(.49,.22,.038),card)
   d.part(f,Vector3(x,h+.1,.021),Vector3(.41,.146,.01),paper)
   lettering(d,f,labels[i/3],Vector3(x,h+.1,.03),95)
 add_child(rustle)
 rustle.volume_db=-24
 var audio=AudioStreamWAV.new()
 audio.mix_rate=22050
 audio.format=AudioStreamWAV.FORMAT_16_BITS
 var data=PackedByteArray()
 data.resize(8400)
 var prev=0.
 for i in 4200:
  var t=i/4200.
  var sample=randf_range(-1.,1.)
  data.encode_s16(i*2,int((sample-prev)*sin(PI*t)*pow(1.-t,2)*22000.))
  prev=sample
 audio.data=data
 rustle.stream=audio

func lettering(d,parent,txt,pos,size_px):
 d.caption(parent,txt,0,0,size_px,"39271b",1700,1,true)
 var label=parent.get_child(-1)
 label.position=pos
 label.rotation=Vector3.ZERO

func open_slot():
 return to_global(Vector3(0,1.03,TRAVEL+.22))

func _process(delta):
 if not visible:
  elapsed=0.
  drawer.position.z=0.
  return
 elapsed=move_toward(elapsed,OPEN_TIME if searching or filing else 0.,delta)
 drawer.position.z=TRAVEL*smoothstep(0.,OPEN_TIME,elapsed)
 if not searching:
  for f in files:f.position.y=lerpf(f.position.y,.105,1.-exp(-16.*delta))
  beat=0.
  return
 if elapsed<OPEN_TIME:return
 beat+=delta
 if beat>=duration:
  beat=0.
  cursor=(cursor+1)%18
  duration=.68 if cursor%4==2 else randf_range(.14,.26)
  if startup_audio:
   rustle.pitch_scale=randf_range(.82,1.22)
   rustle.play()
 var phase=beat/duration
 for i in files.size():
  var f=files[i]
  var tilt=.095 if i<cursor else -.1
  if i==cursor:tilt=lerpf(-.1,.095,smoothstep(.25,1.,phase))
  f.rotation.x=lerpf(f.rotation.x,tilt,1.-exp(-22.*delta))
  f.position.y=.105
  if i==cursor:
   f.position.y+=(.54 if duration>.5 else .105)*sin(phase*PI)
