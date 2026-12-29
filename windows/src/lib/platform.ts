export const isAndroid = /Android/i.test(
  typeof navigator !== "undefined" ? navigator.userAgent : ""
);
