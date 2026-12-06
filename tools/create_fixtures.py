#!/usr/bin/env python3
"""Recreate two independent GDScript test projects and install the same addon in each."""
import pathlib, shutil, struct, zlib, wave, math, json, base64
ROOT=pathlib.Path(__file__).resolve().parents[1]
for name in ['hello_2d','orbit_3d']:
 p=ROOT/'tests'/name
 p.mkdir(parents=True, exist_ok=True)
 shutil.copytree(ROOT/'addons/ipa_exporter',p/'addons/ipa_exporter',dirs_exist_ok=True,
                 ignore=shutil.ignore_patterns('Game.app'))
 (p/'project.godot').write_text('''config_version=5
[application]
config/name="%s"
config/icon="res://project_icon.svg"
run/main_scene="res://main.tscn"
[display]
window/size/viewport_width=640
window/size/viewport_height=480
[rendering]
renderer/rendering_method="gl_compatibility"
textures/vram_compression/import_etc2_astc=true
[editor_plugins]
enabled=PackedStringArray("res://addons/ipa_exporter/plugin.cfg")
''' % name)
 (p/'project_icon.svg').write_text('<svg xmlns="http://www.w3.org/2000/svg" width="256" height="256"><rect width="256" height="256" fill="#e17c24"/></svg>')
 def chunk(t,b): return struct.pack('>I',len(b))+t+b+struct.pack('>I',zlib.crc32(t+b)&0xffffffff)
 png=b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',64,64,8,2,0,0,0))+chunk(b'IDAT',zlib.compress(b''.join(b'\0'+bytes([40,140,210])*64 for _ in range(64))))+chunk(b'IEND',b'')
 (p/'texture.png').write_bytes(png)
 with wave.open(str(p/'tone.wav'),'wb') as w:
  w.setparams((1,2,22050,0,'NONE','not compressed'))
  w.writeframes(b''.join(struct.pack('<h',int(5000*math.sin(i*2*math.pi*440/22050))) for i in range(4410)))
p=ROOT/'tests/hello_2d'
(p/'counter.gd').write_text('class_name IPAExportTestCounter\nextends RefCounted\nvar value := 0\n')
(p/'main.gd').write_text('''extends Control
var counter := IPAExportTestCounter.new()
var clicks := 0
func _ready() -> void:
 $Button.pressed.connect(func():
  clicks += 1
  $Button.text = "Clicks: %d" % clicks
  $Audio.play())
''')
(p/'main.tscn').write_text('''[gd_scene load_steps=4 format=3]
[ext_resource type="Script" path="res://main.gd" id="1"]
[ext_resource type="Texture2D" path="res://texture.png" id="2"]
[ext_resource type="AudioStream" path="res://tone.wav" id="3"]
[node name="Hello2D" type="Control"]
layout_mode = 3
anchors_preset = 15
anchor_right = 1.0
anchor_bottom = 1.0
script = ExtResource("1")
[node name="Button" type="Button" parent="."]
offset_left = 40.0
offset_top = 40.0
offset_right = 400.0
offset_bottom = 120.0
text = "Hello from project A — tap me"
icon = ExtResource("2")
[node name="Audio" type="AudioStreamPlayer" parent="."]
stream = ExtResource("3")
''')
p=ROOT/'tests/orbit_3d'
(p/'main.gd').write_text('''extends Node3D
func _process(delta: float) -> void:
 $Model.rotate_y(delta)
''')
buffer=struct.pack('<9f',-1,0,0,1,0,0,0,2,0)+struct.pack('<3H',0,1,2)+b'\0\0'+struct.pack('<2f',0,1)+struct.pack('<6f',0,0,0,0,0.5,0)
gltf={'asset':{'version':'2.0'},'buffers':[{'byteLength':len(buffer),'uri':'data:application/octet-stream;base64,'+base64.b64encode(buffer).decode()}],
 'bufferViews':[{'buffer':0,'byteOffset':0,'byteLength':36},{'buffer':0,'byteOffset':36,'byteLength':6},{'buffer':0,'byteOffset':44,'byteLength':8},{'buffer':0,'byteOffset':52,'byteLength':24}],
 'accessors':[{'bufferView':0,'componentType':5126,'count':3,'type':'VEC3','min':[-1,0,0],'max':[1,2,0]},{'bufferView':1,'componentType':5123,'count':3,'type':'SCALAR'},{'bufferView':2,'componentType':5126,'count':2,'type':'SCALAR','min':[0],'max':[1]},{'bufferView':3,'componentType':5126,'count':2,'type':'VEC3'}],
 'meshes':[{'primitives':[{'attributes':{'POSITION':0},'indices':1}]}],'nodes':[{'mesh':0,'name':'Triangle'}], 'scenes':[{'nodes':[0]}],'scene':0,
 'animations':[{'name':'Bounce','samplers':[{'input':2,'output':3,'interpolation':'LINEAR'}],'channels':[{'sampler':0,'target':{'node':0,'path':'translation'}}]}]}
(p/'triangle.gltf').write_text(json.dumps(gltf))
(p/'material.tres').write_text('''[gd_resource type="StandardMaterial3D" load_steps=2 format=3]
[ext_resource type="Texture2D" path="res://texture.png" id="1"]
[resource]
albedo_texture = ExtResource("1")
cull_mode = 2
''')
(p/'main.tscn').write_text('''[gd_scene load_steps=6 format=3]
[ext_resource type="Script" path="res://main.gd" id="1"]
[ext_resource type="PackedScene" path="res://triangle.gltf" id="2"]
[ext_resource type="Material" path="res://material.tres" id="3"]
[ext_resource type="AudioStream" path="res://tone.wav" id="4"]
[sub_resource type="BoxMesh" id="Box"]
material = ExtResource("3")
[node name="Orbit3D" type="Node3D"]
script = ExtResource("1")
[node name="Model" parent="." instance=ExtResource("2")]
[node name="Box" type="MeshInstance3D" parent="."]
position = Vector3(2,0,0)
mesh = SubResource("Box")
[node name="Camera" type="Camera3D" parent="."]
position = Vector3(0,1,6)
current = true
[node name="Light" type="DirectionalLight3D" parent="."]
rotation_degrees = Vector3(-45,20,0)
[node name="Audio" type="AudioStreamPlayer" parent="."]
stream = ExtResource("4")
''')
print('Created hello_2d and orbit_3d')
