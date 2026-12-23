"""Passes UDP between a guest and the host with delay, jitter and loss.
usage: bad_network.py LISTEN_PORT HOST_PORT DELAY_MS JITTER_MS LOSS_PERCENT"""
import heapq, random, select, socket, sys, time

listen, host = int(sys.argv[1]), ("127.0.0.1", int(sys.argv[2]))
delay, jitter, loss = (float(a) for a in sys.argv[3:6])
door = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
door.bind(("127.0.0.1", listen))
links, waiting, count = {}, [], 0  # guest address -> socket toward the host
while True:
    wait = max(0.0, waiting[0][0] - time.time()) if waiting else 0.5
    for s in select.select([door, *links.values()], [], [], wait)[0]:
        try:
            data, sender = s.recvfrom(65535)
        except OSError:
            continue
        if s is door:
            if sender not in links:
                links[sender] = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
                links[sender].bind(("127.0.0.1", 0))
            out, goal = links[sender], host
        else:
            out, goal = door, next(a for a, l in links.items() if l is s)
        if random.random() * 100 >= loss:
            count += 1
            heapq.heappush(waiting, (time.time() + (delay + random.random() * jitter) / 1000, count, out, data, goal))
    while waiting and waiting[0][0] <= time.time():
        _, _, out, data, goal = heapq.heappop(waiting)
        out.sendto(data, goal)
