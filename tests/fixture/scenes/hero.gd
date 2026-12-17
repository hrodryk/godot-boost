class_name Hero
extends Node2D

signal died


func _ready() -> void:
	print("hero ready ", Bus.total)
	push_warning("careful")


func _on_timer_timeout() -> void:
	died.emit()
