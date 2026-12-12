extends RefCounted
## Explicit resource dependencies keep every variant in selected-scene exports.
const SOUNDS = {
	&"audit": {
		&"presence": [
			preload("res://assets/audio/creatures/audit_presence_0.wav"),
			preload("res://assets/audio/creatures/audit_presence_1.wav"),
			preload("res://assets/audio/creatures/audit_presence_2.wav"),
		],
		&"warn": [
			preload("res://assets/audio/creatures/audit_warn_0.wav"),
			preload("res://assets/audio/creatures/audit_warn_1.wav"),
		],
	},
	&"spider": {
		&"presence": [
			preload("res://assets/audio/creatures/spider_presence_0.wav"),
			preload("res://assets/audio/creatures/spider_presence_1.wav"),
			preload("res://assets/audio/creatures/spider_presence_2.wav"),
		],
		&"warn": [
			preload("res://assets/audio/creatures/spider_warn_0.wav"),
			preload("res://assets/audio/creatures/spider_warn_1.wav"),
		],
	},
	&"cabinet": {
		&"presence": [
			preload("res://assets/audio/creatures/cabinet_presence_0.wav"),
			preload("res://assets/audio/creatures/cabinet_presence_1.wav"),
			preload("res://assets/audio/creatures/cabinet_presence_2.wav"),
		],
		&"warn": [
			preload("res://assets/audio/creatures/cabinet_warn_0.wav"),
			preload("res://assets/audio/creatures/cabinet_warn_1.wav"),
		],
	},
	&"observer": {
		&"presence": [
			preload("res://assets/audio/creatures/observer_presence_0.wav"),
			preload("res://assets/audio/creatures/observer_presence_1.wav"),
			preload("res://assets/audio/creatures/observer_presence_2.wav"),
		],
		&"warn": [
			preload("res://assets/audio/creatures/observer_warn_0.wav"),
			preload("res://assets/audio/creatures/observer_warn_1.wav"),
		],
	},
	&"hedge": {
		&"presence": [
			preload("res://assets/audio/creatures/hedge_presence_0.wav"),
			preload("res://assets/audio/creatures/hedge_presence_1.wav"),
			preload("res://assets/audio/creatures/hedge_presence_2.wav"),
		],
		&"warn": [
			preload("res://assets/audio/creatures/hedge_warn_0.wav"),
			preload("res://assets/audio/creatures/hedge_warn_1.wav"),
		],
	},
	&"echo": {
		&"presence": [
			preload("res://assets/audio/creatures/echo_presence_0.wav"),
			preload("res://assets/audio/creatures/echo_presence_1.wav"),
			preload("res://assets/audio/creatures/echo_presence_2.wav"),
		],
		&"warn": [
			preload("res://assets/audio/creatures/echo_warn_0.wav"),
			preload("res://assets/audio/creatures/echo_warn_1.wav"),
		],
	},
	&"chief": {
		&"presence": [
			preload("res://assets/audio/creatures/chief_presence_0.wav"),
			preload("res://assets/audio/creatures/chief_presence_1.wav"),
			preload("res://assets/audio/creatures/chief_presence_2.wav"),
		],
		&"warn": [
			preload("res://assets/audio/creatures/chief_warn_0.wav"),
			preload("res://assets/audio/creatures/chief_warn_1.wav"),
		],
		&"phase": [
			preload("res://assets/audio/creatures/chief_phase_0.wav"),
			preload("res://assets/audio/creatures/chief_phase_1.wav"),
		],
	},
}
