// 가입 신청 알림. 푸시에는 내용이 없으므로 문구는 여기서 정한다.
self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', e => e.waitUntil(self.clients.claim()));
self.addEventListener('push', e => {
  e.waitUntil(self.registration.showNotification('새 가입 신청이 있어요', {
    body: '눌러서 회원 승인 화면을 열어주세요.',
    icon: 'icons/icon-192.png',
    tag: 'signup',
    renotify: true,
  }));
});
self.addEventListener('notificationclick', e => {
  e.notification.close();
  e.waitUntil((async () => {
    const [open] = await self.clients.matchAll({ type: 'window' });
    if (!open) return self.clients.openWindow('./#members');
    open.postMessage('members');
    return open.focus();
  })());
});
