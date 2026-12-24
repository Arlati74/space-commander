"""Passes network frames between two interfaces late, unevenly and not always,
for tools/home_routers.sh.
usage: slow_line.py ONE OTHER DELAY_MS JITTER_MS LOSS_PERCENT"""
import collections, random, select, socket, sys, time

ends = [socket.socket(socket.AF_PACKET, socket.SOCK_RAW, socket.htons(3)) for _ in range(2)]
for end, name in zip(ends, sys.argv[1:3]):
    end.bind((name, 0))
delay, jitter, loss = (float(a) for a in sys.argv[3:6])
waiting = [collections.deque(), collections.deque()]  # in order, as on a real line
while True:
    due = [q[0][0] for q in waiting if q]
    ready = select.select(ends, [], [], max(0.0, min(due) - time.time()) if due else 1.0)[0]
    for way, end in enumerate(ends):
        if end in ready:
            frame, info = end.recvfrom(65535)
            if info[2] != socket.PACKET_OUTGOING and random.random() * 100 >= loss:
                last = waiting[way][-1][0] if waiting[way] else 0
                waiting[way].append((max(last, time.time() + (delay + random.random() * jitter) / 1000), frame))
        q = waiting[way]
        while q and q[0][0] <= time.time():
            ends[1 - way].send(q.popleft()[1])
