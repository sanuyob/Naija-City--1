extends Resource
class_name WeaponData
## Everything that sets one gun apart from another. See data/carbine.tres.

@export var display_name := "CARBINE"
## Holding FIRE repeats. Off: one shot for each press.
@export var automatic := true
@export var magazine := 30
@export var reserve := 150
## Seconds between shots.
@export var fire_interval := 0.12
@export var reload_seconds := 1.45
## Seconds the weapon must be up before the first shot. 0 fires on the press.
@export var raise_seconds := 0.0
@export var bullet_speed := 75.0
@export var body_damage := 34
@export var head_damage := 68
## Camera kick per shot, radians: up, and either side.
@export var recoil_up := 0.006
@export var recoil_side := 0.004
## Rounds given by one press of FIRE when more than 1, and the gap between them.
## fire_interval is then the rest after a burst.
@export var burst := 1
@export var burst_interval := 0.07
## How quickly the view comes back from the kick, and the most it can climb.
@export var recoil_recovery := 9.0
@export var recoil_limit := 0.05
