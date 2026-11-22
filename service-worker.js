"use strict";

const CACHE_NAME = "nightlife-shell-v1";
const SCOPE_URL = new URL(self.registration.scope);
const SHELL_URLS = [
  new URL("index.html", SCOPE_URL).href,
  new URL("manifest.webmanifest", SCOPE_URL).href,
  new URL("icons/icon-192.png", SCOPE_URL).href,
  new URL("icons/icon-512.png", SCOPE_URL).href,
  new URL("vendor/qrcode-generator.js", SCOPE_URL).href
];

self.addEventListener("install", (event) => {
  event.waitUntil((async () => {
    const cache = await caches.open(CACHE_NAME);
    await cache.addAll(SHELL_URLS);
    await self.skipWaiting();
  })());
});

self.addEventListener("activate", (event) => {
  event.waitUntil((async () => {
    const cacheNames = await caches.keys();
    await Promise.all(cacheNames
      .filter((name) => name.startsWith("nightlife-shell-") && name !== CACHE_NAME)
      .map((name) => caches.delete(name)));
    await self.clients.claim();
  })());
});

function isBackendRequest(url) {
  return /(^|\.)supabase\.co$/i.test(url.hostname) ||
    /\/(auth|rest|storage|functions|realtime)\/v1(?:\/|$)/i.test(url.pathname);
}

self.addEventListener("fetch", (event) => {
  const request = event.request;
  if (request.method !== "GET") return;

  const url = new URL(request.url);
  if (url.origin !== SCOPE_URL.origin || !url.pathname.startsWith(SCOPE_URL.pathname)) return;
  if (isBackendRequest(url)) return;

  if (request.mode === "navigate") {
    event.respondWith(fetch(request).catch(async () => {
      const fallback = await caches.match(new URL("index.html", SCOPE_URL).href);
      return fallback || Response.error();
    }));
    return;
  }

  if (SHELL_URLS.includes(url.href)) {
    event.respondWith((async () => {
      const cached = await caches.match(request);
      try {
        const response = await fetch(request);
        if (response.ok) {
          const cache = await caches.open(CACHE_NAME);
          await cache.put(request, response.clone());
        }
        return response;
      } catch {
        return cached || Response.error();
      }
    })());
  }
});

