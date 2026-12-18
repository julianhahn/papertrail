extends Node3D

# Blender +Y becomes -Z in Godot. The reference cover edge is at Y=10.
const MODEL=preload("res://assets/github_clip.glb")
const SCALE=.0076
const CENTER=Vector3(.383,.04225,-.642+10*SCALE)
const RADIUS=12.69*SCALE
static var silver:ShaderMaterial

static func attach(folder):
 if silver==null:make_metal()
 var clip=MODEL.instantiate()
 clip.name="GitHubClip"
 clip.position=CENTER
 clip.scale=Vector3.ONE*SCALE
 for mesh in clip.find_children("*","MeshInstance3D",true,false):
  mesh.material_override=silver
 folder.add_child(clip)

static func make_metal():
 silver=ShaderMaterial.new()
 var shader=Shader.new()
 shader.code="""
shader_type spatial;
render_mode unshaded,cull_disabled;
varying vec3 local;
void vertex(){local=VERTEX*.0076;}
float grain(vec2 p){
 vec3 q=fract(p.xyx*vec3(.1031,.1030,.0973));
 q+=dot(q,q.yzx+33.33);
 return fract((q.x+q.y)*q.z);
}
float noise2(vec2 p){
 vec2 i=floor(p), f=fract(p);
 f=f*f*(3.-2.*f);
 return mix(mix(grain(i),grain(i+vec2(1,0)),f.x),
            mix(grain(i+vec2(0,1)),grain(i+vec2(1)),f.x),f.y);
}
void fragment(){
 // Keep the wear fixed to the wire and fade fine marks at desk distance.
 vec2 p=local.xz+local.y*vec2(.42,.73);
 float detail=1.-smoothstep(.00024,.0012,length(fwidth(p)));
 float patina=noise2(p*190.);
 float grit=noise2(p*2700.)-.5;
 vec2 brush=vec2(dot(p,vec2(.8,.6)),dot(p,vec2(-.6,.8)));
 float scuff=smoothstep(.72,.93,noise2(brush*vec2(370.,3400.)))*detail;
 vec3 n=normalize(NORMAL+vec3(.06,-.09,0.)*(grit*detail+scuff));
 vec3 r=mat3(INV_VIEW_MATRIX)*reflect(-VIEW,n);
 // Broad overhead reflection and warm bounce from the paper.
 float sky=smoothstep(-.55,.88,r.y);
 float shine=pow(max(0.,dot(r,normalize(vec3(-.5,.85,.25)))),5.);
 vec3 metal=mix(vec3(.39,.375,.345),vec3(.79,.80,.80),sky);
 metal+=.22*shine+.15*(patina-.5)+.18*grit*detail-.21*scuff;
 ALBEDO=metal;
}"""
 silver.shader=shader
