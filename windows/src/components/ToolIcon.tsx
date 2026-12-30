type Props = { id: string; className?: string };

const PATHS: Record<string, string> = {
  wifi: '<path d="M3.5 9a13 13 0 0 1 17 0"/><path d="M6.5 12.3a9 9 0 0 1 11 0"/><path d="M9.5 15.6a5 5 0 0 1 5 0"/><circle cx="12" cy="19" r="1"/>',
  calculator: '<rect x="5" y="3" width="14" height="18" rx="3"/><path d="M8 8h8"/><path d="M8 13h2M14 13h2M8 17h2M14 17h2"/>',
  calendar: '<rect x="4" y="5" width="16" height="15" rx="3"/><path d="M4 10h16M8 3v4M16 3v4"/>',
  currency: '<circle cx="12" cy="12" r="8"/><path d="M9 9.5c0-1.3 1.3-2 3-2s3 .8 3 2-1.3 2-3 2-3 .8-3 2 1.3 2 3 2 3-.8 3-2"/><path d="M12 6v12"/>',
  qr: '<rect x="5" y="5" width="5" height="5" rx="1"/><rect x="14" y="5" width="5" height="5" rx="1"/><rect x="5" y="14" width="5" height="5" rx="1"/><path d="M14 14h2v2M18 18h1M14 18h1M18 14h1"/>',
  mergePdf: '<rect x="4" y="3" width="11" height="15" rx="2"/><rect x="9" y="6" width="11" height="15" rx="2"/><path d="M12 12h5M12 15h5"/>',
  pdfTools: '<path d="M7 3h7l4 4v14H7z"/><path d="M14 3v4h4"/><path d="M10 12h5M10 16h5"/>',
  imagesToPdf: '<rect x="3.5" y="5" width="17" height="14" rx="3"/><circle cx="9" cy="10" r="1.6"/><path d="M4 17l4.5-4 3 2.6 2.5-2.2L20 17"/>',
  markdown: '<rect x="3" y="6" width="18" height="12" rx="3"/><path d="M7 15V9l3 3 3-3v6"/><path d="M16 9v6M14 13l2 2 2-2"/>',
  ocr: '<rect x="4" y="4" width="16" height="14" rx="2"/><path d="M8 8h5M8 12h8"/>',
  health: '<path d="M12 20s-7-4.6-7-10a4 4 0 0 1 7-2.6A4 4 0 0 1 19 10c0 5.4-7 10-7 10z"/>',
  parcel: '<path d="M4 8l8-4 8 4v8l-8 4-8-4z"/><path d="M4 8l8 4 8-4"/><path d="M12 12v8"/>',
  meeting: '<rect x="9" y="3" width="6" height="11" rx="3"/><path d="M6 11a6 6 0 0 0 12 0"/><path d="M12 17v4M9 21h6"/>',
  idPhoto: '<rect x="6" y="3" width="12" height="18" rx="3"/><circle cx="12" cy="10" r="2.4"/><path d="M8.5 17c.8-1.6 2-2.2 3.5-2.2s2.7.6 3.5 2.2"/>',
  ofd: '<path d="M7 3h7l4 4v14H7z"/><path d="M14 3v4h4"/><circle cx="12" cy="14" r="2.6"/>',
  fallback: '<rect x="5" y="5" width="14" height="14" rx="3"/><path d="M9 12h6"/>',
};

export default function ToolIcon({ id, className }: Props) {
  const inner = PATHS[id] || PATHS.fallback;
  return (
    <span
      className={className ? "m-ico " + className : "m-ico"}
      aria-hidden="true"
      dangerouslySetInnerHTML={{ __html: `<svg viewBox="0 0 24 24">${inner}</svg>` }}
    />
  );
}
