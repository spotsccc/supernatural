class_name EnemySounds
extends Resource
## Голос врага: списки вариантов на каждый случай. Пустой список — тишина.

@export var breath: Array[AudioStream] = []  ## сонное дыхание: каждый враг берёт себе одно
@export var growl: Array[AudioStream] = []   ## насторожен; им же растерянно ворчит, пока просыпается
@export var scream: Array[AudioStream] = []  ## бросился на игрока: зомби кричит на бегу, вурдалак на месте
@export var absorb: Array[AudioStream] = []  ## пуля увязла без вреда
@export var attack: Array[AudioStream] = []
@export var pain: Array[AudioStream] = []
@export var death: Array[AudioStream] = []
