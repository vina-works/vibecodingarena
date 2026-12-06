// Rendu PDF binaire du Carnet du mois via pdf-lib (compatible Deno sans I/O).
// Met en page la couverture, les chiffres clés, les récits déterministes, les
// temps forts et les photos disponibles avec gestion des sauts de page.

import { PDFDocument, type PDFFont, type PDFPage, rgb, StandardFonts } from "npm:pdf-lib@1.17.1";
import type { RecapNarrative } from "./narration.ts";

export type EmbeddedPhoto = {
  data: Uint8Array;
  caption?: string;
};

const PAGE_WIDTH = 595.28; // A4 largeur en points
const PAGE_HEIGHT = 841.89; // A4 hauteur en points
const MARGIN = 44;
const CONTENT_WIDTH = PAGE_WIDTH - MARGIN * 2;
const FOOTER_TOP = 36;

const COLORS = {
  bannerBg: rgb(0.95, 0.91, 0.85),
  accent: rgb(0.68, 0.34, 0.22),
  ink: rgb(0.15, 0.14, 0.14),
  muted: rgb(0.42, 0.40, 0.38),
  cardBg: rgb(0.97, 0.96, 0.94),
  border: rgb(0.86, 0.82, 0.77),
};

/**
 * Normalise une chaîne pour les polices standard WinAnsi de pdf-lib : remplace
 * les ligatures françaises (`œ`/`Œ`), tirets typographiques et espaces fines,
 * puis retire tout caractère hors WinAnsi (emojis notamment) pour éviter tout
 * échec d'encodage lors du rendu.
 */
export function sanitizeWinAnsi(raw: string): string {
  const replaced = raw
    .replaceAll("œ", "oe")
    .replaceAll("Œ", "OE")
    .replaceAll("—", "-")
    .replaceAll("–", "-")
    .replaceAll("’", "'")
    .replaceAll("‘", "'")
    .replaceAll("“", '"')
    .replaceAll("”", '"')
    .replaceAll("…", "...")
    .replaceAll("\u00A0", " ")
    .replaceAll("\u202F", " ")
    .replaceAll("·", "-");

  let out = "";
  for (const ch of replaced) {
    const code = ch.codePointAt(0) ?? 0;
    if (
      ch === "\n" ||
      ch === "€" ||
      (code >= 0x20 && code <= 0x7e) ||
      (code >= 0xa0 && code <= 0xff)
    ) {
      out += ch;
    }
  }
  return out;
}

function wrapText(text: string, font: PDFFont, size: number, maxWidth: number): string[] {
  const clean = sanitizeWinAnsi(text).trim();
  if (!clean) return [];
  const paragraphs = clean.split(/\r?\n/);
  const lines: string[] = [];

  for (const paragraph of paragraphs) {
    const words = paragraph.split(/\s+/).filter(Boolean);
    if (words.length === 0) continue;
    let current = words[0];
    for (let i = 1; i < words.length; i++) {
      const candidate = `${current} ${words[i]}`;
      if (font.widthOfTextAtSize(candidate, size) <= maxWidth) {
        current = candidate;
      } else {
        lines.push(current);
        current = words[i];
      }
    }
    lines.push(current);
  }
  return lines;
}

function isPng(bytes: Uint8Array): boolean {
  return bytes.length >= 8 &&
    bytes[0] === 0x89 &&
    bytes[1] === 0x50 &&
    bytes[2] === 0x4e &&
    bytes[3] === 0x47;
}

function isJpeg(bytes: Uint8Array): boolean {
  return bytes.length >= 3 &&
    bytes[0] === 0xff &&
    bytes[1] === 0xd8 &&
    bytes[2] === 0xff;
}

export async function renderRecapPdf(
  narrative: RecapNarrative,
  photos: EmbeddedPhoto[] = [],
): Promise<Uint8Array> {
  const doc = await PDFDocument.create();
  doc.setTitle(sanitizeWinAnsi(narrative.title));
  doc.setCreator("Simone - Carnet du mois");

  const regular = await doc.embedFont(StandardFonts.Helvetica);
  const bold = await doc.embedFont(StandardFonts.HelveticaBold);

  let page: PDFPage = doc.addPage([PAGE_WIDTH, PAGE_HEIGHT]);
  let y = PAGE_HEIGHT - MARGIN;

  const ensureSpace = (needed: number) => {
    if (y - needed >= FOOTER_TOP + 12) return;
    page = doc.addPage([PAGE_WIDTH, PAGE_HEIGHT]);
    y = PAGE_HEIGHT - MARGIN;
  };

  const drawLines = (
    lines: string[],
    font: PDFFont,
    size: number,
    lineHeight: number,
    color = COLORS.ink,
    x = MARGIN,
  ) => {
    for (const line of lines) {
      ensureSpace(lineHeight);
      page.drawText(line, { x, y: y - size, size, font, color });
      y -= lineHeight;
    }
  };

  const drawSection = (heading: string, body: string) => {
    const headingClean = sanitizeWinAnsi(heading);
    const bodyLines = wrapText(body, regular, 10.5, CONTENT_WIDTH);
    ensureSpace(24 + Math.min(bodyLines.length, 2) * 15);
    page.drawText(headingClean, {
      x: MARGIN,
      y: y - 13,
      size: 13,
      font: bold,
      color: COLORS.accent,
    });
    y -= 20;
    drawLines(bodyLines, regular, 10.5, 15, COLORS.ink);
    y -= 10;
  };

  // En-tête de couverture
  const titleLines = wrapText(narrative.title, bold, 17, CONTENT_WIDTH - 24);
  const bannerHeight = 46 + titleLines.length * 22;
  page.drawRectangle({
    x: MARGIN,
    y: y - bannerHeight,
    width: CONTENT_WIDTH,
    height: bannerHeight,
    color: COLORS.bannerBg,
    borderColor: COLORS.border,
    borderWidth: 1,
  });
  page.drawText(sanitizeWinAnsi("SIMONE - CARNET DU MOIS"), {
    x: MARGIN + 14,
    y: y - 18,
    size: 9,
    font: bold,
    color: COLORS.accent,
  });
  let titleY = y - 26;
  for (const line of titleLines) {
    page.drawText(line, {
      x: MARGIN + 14,
      y: titleY - 16,
      size: 17,
      font: bold,
      color: COLORS.ink,
    });
    titleY -= 21;
  }
  page.drawText(sanitizeWinAnsi(narrative.subtitle), {
    x: MARGIN + 14,
    y: titleY - 8,
    size: 10.5,
    font: regular,
    color: COLORS.muted,
  });
  y -= bannerHeight + 16;

  // Bloc chiffres clés
  const stats = narrative.summaryStats;
  const statsBoxHeight = 52;
  ensureSpace(statsBoxHeight + 14);
  page.drawRectangle({
    x: MARGIN,
    y: y - statsBoxHeight,
    width: CONTENT_WIDTH,
    height: statsBoxHeight,
    color: COLORS.cardBg,
    borderColor: COLORS.border,
    borderWidth: 1,
  });
  const statItems = [
    `${stats.activities_count} activité(s) - ${stats.attended_count} participation(s)`,
    `${stats.journal_entries_count} nouvelle(s) EHPAD - ${stats.photos_count} photo(s)`,
    `${stats.tasks_done_count}/${stats.tasks_total_count} tâche(s) faite(s) - ${stats.circle_members_count} proche(s)`,
  ];
  let statY = y - 15;
  for (const item of statItems) {
    page.drawText(sanitizeWinAnsi(item), {
      x: MARGIN + 12,
      y: statY,
      size: 9.5,
      font: bold,
      color: COLORS.ink,
    });
    statY -= 14;
  }
  y -= statsBoxHeight + 16;

  // Sections narratives
  drawSection("En un coup d'oeil", narrative.introParagraph);
  drawSection("Activités et sorties", narrative.activitiesParagraph);
  drawSection("Nouvelles du journal EHPAD", narrative.journalParagraph);
  drawSection("Entraide et planning du cercle", narrative.tasksParagraph);

  if (narrative.highlights.length > 0) {
    ensureSpace(34);
    page.drawText(sanitizeWinAnsi("Temps forts retenus"), {
      x: MARGIN,
      y: y - 13,
      size: 13,
      font: bold,
      color: COLORS.accent,
    });
    y -= 22;
    for (const item of narrative.highlights) {
      const labelLines = wrapText(`- ${item.label}`, bold, 10, CONTENT_WIDTH - 8);
      const detailLines = wrapText(item.detail, regular, 9.5, CONTENT_WIDTH - 18);
      ensureSpace((labelLines.length + detailLines.length) * 14 + 6);
      drawLines(labelLines, bold, 10, 14, COLORS.ink, MARGIN + 4);
      drawLines(detailLines, regular, 9.5, 13, COLORS.muted, MARGIN + 14);
      y -= 4;
    }
    y -= 6;
  }

  // Photos souvenirs intégrées si valides
  const validPhotos: { image: Awaited<ReturnType<PDFDocument["embedPng"]>>; caption?: string }[] = [];
  for (const photo of photos.slice(0, 4)) {
    try {
      if (isPng(photo.data)) {
        validPhotos.push({ image: await doc.embedPng(photo.data), caption: photo.caption });
      } else if (isJpeg(photo.data)) {
        validPhotos.push({ image: await doc.embedJpg(photo.data), caption: photo.caption });
      }
    } catch {
      // Une image corrompue ou non décodable est ignorée sans faire échouer le PDF.
    }
  }

  if (validPhotos.length > 0) {
    ensureSpace(170);
    page.drawText(sanitizeWinAnsi("Photos du mois"), {
      x: MARGIN,
      y: y - 13,
      size: 13,
      font: bold,
      color: COLORS.accent,
    });
    y -= 22;
    for (const entry of validPhotos) {
      const maxPhotoWidth = 240;
      const maxPhotoHeight = 140;
      const scale = Math.min(maxPhotoWidth / entry.image.width, maxPhotoHeight / entry.image.height, 1);
      const drawWidth = Math.max(entry.image.width * scale, 1);
      const drawHeight = Math.max(entry.image.height * scale, 1);
      ensureSpace(drawHeight + 24);
      page.drawImage(entry.image, {
        x: MARGIN,
        y: y - drawHeight,
        width: drawWidth,
        height: drawHeight,
      });
      y -= drawHeight + 6;
      if (entry.caption) {
        const capLines = wrapText(entry.caption, regular, 9, CONTENT_WIDTH);
        drawLines(capLines, regular, 9, 12, COLORS.muted);
      }
      y -= 8;
    }
  }

  drawSection("Mot de la fin", narrative.closingParagraph);

  // Pied de page sur chaque page
  const pages = doc.getPages();
  for (let i = 0; i < pages.length; i++) {
    const p = pages[i];
    p.drawLine({
      start: { x: MARGIN, y: FOOTER_TOP },
      end: { x: PAGE_WIDTH - MARGIN, y: FOOTER_TOP },
      thickness: 0.5,
      color: COLORS.border,
    });
    p.drawText(
      sanitizeWinAnsi(`Carnet généré par Simone - Page ${i + 1} sur ${pages.length}`),
      {
        x: MARGIN,
        y: FOOTER_TOP - 14,
        size: 8.5,
        font: regular,
        color: COLORS.muted,
      },
    );
  }

  return await doc.save();
}
