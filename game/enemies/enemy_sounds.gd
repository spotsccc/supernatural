class_name EnemySounds
extends Resource
## Голос врага: списки вариантов на каждый случай. Пустой список — тишина.

@export var breath: Array[AudioStream] = []  ## сонное дыхание: каждый враг берёт себе одно
@export var growl: Array[AudioStream] = []   ## насторожен; им же растерянно ворчит, пока просыпается
@export var scream: Array[AudioStream] = []  ## бросился на игрока: зомби кричит на бегу, вурдалак на месте
@export var absorb: Array[AudioStream] = []  ## пуля увязла без вреда
@export var murmur: Array[AudioStream] = []  ## подаёт голос, пока бодрствует: шёпот банши, вой вурдалака на бегу
@export var murmur_pause := Vector2(0.8, 2.5)  ## тишина между murmur, от и до, с
@export var step: Array[AudioStream] = []    ## тяжёлый шаг по земле
@export var step_indoors: Array[AudioStream] = []  ## тяжёлый шаг по каменному полу церкви
@export var drop: Array[AudioStream] = []    ## рухнул на колени или уронил руку
@export var slam: Array[AudioStream] = []    ## тяжёлый удар о землю: кулаки, падение всей туши
@export var attack: Array[AudioStream] = []
@export var pain: Array[AudioStream] = []
@export var death: Array[AudioStream] = []
