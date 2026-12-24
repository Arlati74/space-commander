"""Tells whoever asks which address they come from, for tools/home_routers.sh.
usage: stun_server.py ADDRESS PORT"""
import socket, struct, sys

door = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
door.bind((sys.argv[1], int(sys.argv[2])))
while True:
    asked, (ip, port) = door.recvfrom(2048)
    if len(asked) >= 20 and asked[:2] == b"\0\1":
        seen = struct.pack("!HHBBHI", 0x20, 8, 0, 1, port ^ 0x2112, struct.unpack("!I", socket.inet_aton(ip))[0] ^ 0x2112A442)
        door.sendto(b"\1\1" + struct.pack("!H", len(seen)) + asked[4:20] + seen, (ip, port))
