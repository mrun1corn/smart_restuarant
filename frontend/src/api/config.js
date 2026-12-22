// Default to the host that serves the page, so phones/tablets on the LAN reach this
// machine instead of their own "localhost". Override with VITE_API_BASE_URL / VITE_SOCKET_URL.
const host = window.location.hostname || 'localhost';
const isHttps = window.location.protocol === 'https:';
const base = isHttps ? window.location.origin : `${window.location.protocol}//${host}:5000`;

export const API_BASE_URL = import.meta.env.VITE_API_BASE_URL || `${base}/api/v1`;
export const SOCKET_URL = import.meta.env.VITE_SOCKET_URL || base;
