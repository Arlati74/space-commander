class_name ShipInput
extends RefCounted
## One tick of pilot commands. Keyboard, AI and the network all produce this.

var thrust := Vector3.ZERO ## x right, y up, z forward; each -1..1
var turn := Vector3.ZERO ## x pitch up, y yaw right, z roll right; each -1..1
var boost := false
var brake := false
var coupled := true
var fire := false
var gimbal := 1.0 ## share of the full gimbal angle these controls are given
var target := -1 ## fighter to aim at, or -1 to let the ship choose
var limiter := 1.0 ## fraction of cruise speed the pilot allows
