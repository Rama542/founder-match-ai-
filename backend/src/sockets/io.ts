import type { Server } from 'socket.io';

let io: Server | null = null;
const online = new Map<string, number>();

export function setIo(server: Server) {
  io = server;
}

export function emitToUser(userId: string, event: string, payload: unknown) {
  io?.to(`user:${userId}`).emit(event, payload);
}

export function markOnline(userId: string, delta: 1 | -1): boolean {
  const n = Math.max(0, (online.get(userId) ?? 0) + delta);
  if (n === 0) online.delete(userId);
  else online.set(userId, n);
  return n > 0;
}

export function isOnline(userId: string): boolean {
  return (online.get(userId) ?? 0) > 0;
}
