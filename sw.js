// 회원 신청과 주문 알림. 푸시에는 내용이 없으므로 문구는 여기서 정한다.
self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', e => e.waitUntil(self.clients.claim()));
self.addEventListener('push', e => {
  e.waitUntil(self.registration.showNotification('공감타로에 새 소식이 있어요', {
    body: '회원 신청이나 주문이 들어왔어요. 눌러서 확인해 주세요.',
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
