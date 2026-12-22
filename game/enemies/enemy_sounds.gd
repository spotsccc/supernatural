class_name EnemySounds
extends Resource
## Голос врага: списки вариантов на каждый случай. Пустой список — тишина.

@export var breath: Array[AudioStream] = []  ## сонное дыхание, по кругу
@export var growl: Array[AudioStream] = []   ## насторожен
@export var scream: Array[AudioStream] = []  ## проснулся
@export var absorb: Array[AudioStream] = []  ## пуля увязла без вреда
@export var attack: Array[AudioStream] = []
@export var pain: Array[AudioStream] = []
@export var death: Array[AudioStream] = []
