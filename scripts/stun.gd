class_name Stun
extends RefCounted
## Finds the addresses at which other players may reach a port of this machine:
## its own ones, and the one the home router shows to the outside, which servers
## on the internet can tell (STUN, RFC 8489).
##
## The router keeps that address only for the port that asked. So this asks from
## the port the match will use, and the match then takes the port over.

const SERVERS: Array[String] = ["stun.cloudflare.com:3478", "stun.l.google.com:19302"]
const COOKIE := 0x2112A442
const PATIENCE := 1.5
const MOST := 8 ## addresses told to others

var socket := PacketPeerUDP.new()
var outside: Array = [] ## [address, port] as seen from the internet
var server: Array = [] ## the first server that answered, to stay in touch with
var done := false

var _asked: Array[Dictionary] = [] ## name, port, look-up, ip, answered
var _stamp := Crypto.new().generate_random_bytes(12)
var _left := PATIENCE
var _again := 0.0


func _init() -> void:
	socket.bind(0)
	var servers := SERVERS.duplicate()
	if OS.has_environment("SPACE_COMMANDER_STUN"): # for tests
		servers.assign(OS.get_environment("SPACE_COMMANDER_STUN").split(",", false))
	for s in servers:
		_asked.append({"port": int(s.get_slice(":", 1)), "look_up": IP.resolve_hostname_queue_item(s.get_slice(":", 0), IP.TYPE_IPV4), "ip": "", "answered": false})


func close() -> void:
	socket.close()
	for a in _asked:
		if a.look_up >= 0:
			IP.erase_resolve_item(a.look_up)
			a.look_up = -1


func poll(dt: float) -> void:
	if done:
		return
	_left -= dt
	_again -= dt
	for a in _asked:
		if a.look_up >= 0 and IP.get_resolve_item_status(a.look_up) != IP.RESOLVER_STATUS_WAITING:
			if IP.get_resolve_item_status(a.look_up) == IP.RESOLVER_STATUS_DONE:
				a.ip = IP.get_resolve_item_address(a.look_up)
			IP.erase_resolve_item(a.look_up)
			a.look_up = -1
			_again = 0.0
	if _again <= 0.0:
		_again = 0.3
		for a in _asked:
			if a.ip != "" and not a.answered:
				socket.set_dest_address(a.ip, a.port)
				socket.put_packet(question(_stamp))
	while socket.get_available_packet_count() > 0:
		var packet := socket.get_packet()
		var from := socket.get_packet_ip()
		var place := answer(packet, _stamp)
		if place.is_empty():
			continue
		for a in _asked:
			if a.ip == from:
				a.answered = true
		if server.is_empty():
			server = [from, socket.get_packet_port()]
		if not place in outside:
			outside.append(place)
	done = _left <= 0.0 or _asked.all(func(a: Dictionary) -> bool: return a.answered)


## Every address worth trying, the nearest first.
func places() -> Array:
	var port := socket.get_local_port()
	var near := []
	var six := []
	for ip in IP.get_local_addresses():
		if ip.count(".") == 3:
			if not ip.begins_with("127.") and not ip.begins_with("169.254."):
				near.append([ip, port])
		elif ip.left(1) in ["2", "3"] and ip.get_slice(":", 0).length() == 4: # reachable from outside, no router in between
			six.append([ip, port])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0].begins_with("192.168.") and not b[0].begins_with("192.168."))
	var all := near.slice(0, 3)
	for place: Array in outside + six.slice(0, 3):
		if not place in all:
			all.append(place)
	return all.slice(0, MOST)


## Places that another player sent, without anything that is not one.
static func check(all: Variant) -> Array:
	var out := []
	if all is Array:
		for place: Variant in all.slice(0, MOST):
			if place is Array and place.size() == 2 and place[0] is String and (place[1] is float or place[1] is int) \
					and int(place[1]) in range(1024, 65536) and _is_one_machine(place[0]):
				out.append([place[0], int(place[1])])
	return out


static func _is_one_machine(ip: String) -> bool:
	if not ip.is_valid_ip_address():
		return false
	if ip.contains(":"):
		return ip.left(1) in ["2", "3"]
	return int(ip.get_slice(".", 0)) in range(1, 224) and not ip.begins_with("127.")


static func question(stamp: PackedByteArray) -> PackedByteArray:
	var b := StreamPeerBuffer.new()
	b.big_endian = true
	b.put_u16(1)
	b.put_u16(0)
	b.put_u32(COOKIE)
	b.put_data(stamp)
	return b.data_array


## The [address, port] in a server's answer, or [] if it is not one.
static func answer(packet: PackedByteArray, stamp: PackedByteArray) -> Array:
	if packet.size() < 20 or packet.slice(8, 20) != stamp:
		return []
	var b := StreamPeerBuffer.new()
	b.big_endian = true
	b.data_array = packet
	if b.get_u16() != 0x0101:
		return []
	b.seek(20)
	while b.get_available_bytes() >= 4:
		var kind := b.get_u16()
		var size := b.get_u16()
		var start := b.get_position()
		if size > b.get_available_bytes():
			return []
		if kind == 0x0020 and size >= 8:
			b.get_u8()
			if b.get_u8() == 1:
				var port := b.get_u16() ^ (COOKIE >> 16)
				var ip := b.get_u32() ^ COOKIE
				return ["%d.%d.%d.%d" % [ip >> 24 & 255, ip >> 16 & 255, ip >> 8 & 255, ip & 255], port]
		b.seek(mini(start + (size + 3 & ~3), packet.size()))
	return []
