extends Control
var counter := IPAExportTestCounter.new()
var clicks := 0
func _ready() -> void:
 $Button.pressed.connect(func():
  clicks += 1
  $Button.text = "Clicks: %d" % clicks
  $Audio.play())
