// Moteur déterministe de narration du Carnet du mois (sans LLM).
// Agrège les données partagées du mois autour de la personne aidée et compose
// des paragraphes en français, sans jargon, sans emoji, sans point médian ni
// tiret cadratin.

export type RecapActivity = {
  id: string;
  title: string;
  theme: string;
  location: string;
  startsAt: string;
  attendance: "venu" | "pas_venu" | null;
  attendanceNote: string | null;
  status: "proposee" | "acceptee" | "refusee";
  photos: string[];
};

export type RecapJournalEntry = {
  id: string;
  content: string;
  mood: string | null;
  meal: string | null;
  entryDate: string;
};

export type RecapTask = {
  id: string;
  title: string;
  type: "rdv" | "course" | "depense" | "accompagnement";
  status: "a_faire" | "en_attente" | "pris_en_charge" | "fait";
  note: string;
  dueAt: string | null;
  amount: number | null;
};

export type RecapSourceData = {
  careRecipientId: string;
  careRecipientName: string;
  periodMonth: string;
  circleMemberNames: string[];
  activities: RecapActivity[];
  journalEntries: RecapJournalEntry[];
  tasks: RecapTask[];
};

export type SummaryStats = {
  activities_count: number;
  attended_count: number;
  photos_count: number;
  journal_entries_count: number;
  tasks_done_count: number;
  tasks_total_count: number;
  circle_members_count: number;
  top_themes: string[];
};

export type RecapHighlight = {
  label: string;
  detail: string;
};

export type RecapNarrative = {
  title: string;
  subtitle: string;
  summaryStats: SummaryStats;
  introParagraph: string;
  activitiesParagraph: string;
  journalParagraph: string;
  tasksParagraph: string;
  closingParagraph: string;
  highlights: RecapHighlight[];
  photoUrls: string[];
};

const FRENCH_MONTHS = [
  "janvier",
  "février",
  "mars",
  "avril",
  "mai",
  "juin",
  "juillet",
  "août",
  "septembre",
  "octobre",
  "novembre",
  "décembre",
] as const;

const MAX_TITLE_LENGTH = 200;

export function previousMonth(now: Date = new Date()): string {
  const year = now.getUTCFullYear();
  const month = now.getUTCMonth() + 1;
  if (month === 1) return `${year - 1}-12`;
  return `${year}-${String(month - 1).padStart(2, "0")}`;
}

export function monthDateRange(periodMonth: string): {
  startIso: string;
  endIso: string;
  startDate: string;
  endDate: string;
} {
  const [yearText, monthText] = periodMonth.split("-");
  const year = Number(yearText);
  const month = Number(monthText);
  const startDate = `${yearText}-${monthText}-01`;
  const nextYear = month === 12 ? year + 1 : year;
  const nextMonth = month === 12 ? 1 : month + 1;
  const endDate = `${nextYear}-${String(nextMonth).padStart(2, "0")}-01`;
  return {
    startIso: `${startDate}T00:00:00.000Z`,
    endIso: `${endDate}T00:00:00.000Z`,
    startDate,
    endDate,
  };
}

export function formatFrenchMonth(periodMonth: string): string {
  const [yearText, monthText] = periodMonth.split("-");
  const monthIndex = Number(monthText) - 1;
  const monthName = FRENCH_MONTHS[monthIndex] ?? periodMonth;
  return `${monthName} ${yearText}`;
}

function cleanText(raw: string | null | undefined): string {
  return (raw ?? "").replace(/\s+/g, " ").trim();
}

function formatList(items: string[]): string {
  const clean = items.map(cleanText).filter(Boolean);
  if (clean.length === 0) return "";
  if (clean.length === 1) return clean[0];
  if (clean.length === 2) return `${clean[0]} et ${clean[1]}`;
  return `${clean.slice(0, -1).join(", ")} et ${clean[clean.length - 1]}`;
}

function clampTitle(title: string): string {
  if (title.length <= MAX_TITLE_LENGTH) return title;
  return `${title.slice(0, MAX_TITLE_LENGTH - 3).trimEnd()}...`;
}

function shortDate(isoOrDate: string): string {
  const datePart = isoOrDate.slice(0, 10);
  const [year, month, day] = datePart.split("-");
  if (!year || !month || !day) return isoOrDate;
  const monthName = FRENCH_MONTHS[Number(month) - 1] ?? month;
  const dayNum = Number(day);
  const dayLabel = dayNum === 1 ? "1er" : String(dayNum);
  return `${dayLabel} ${monthName}`;
}

export function buildRecapNarrative(data: RecapSourceData): RecapNarrative {
  const recipientName = cleanText(data.careRecipientName) || "ton proche";
  const monthLabel = formatFrenchMonth(data.periodMonth);
  const memberNames = [...new Set(data.circleMemberNames.map(cleanText).filter(Boolean))];

  const activeActivities = data.activities.filter((a) => a.status !== "refusee");
  const attendedActivities = activeActivities.filter((a) => a.attendance === "venu");
  const photoUrls = [...new Set(activeActivities.flatMap((a) => a.photos).map(cleanText).filter(Boolean))];

  const themeCounts = new Map<string, number>();
  for (const activity of activeActivities) {
    const theme = cleanText(activity.theme);
    if (!theme) continue;
    themeCounts.set(theme, (themeCounts.get(theme) ?? 0) + 1);
  }
  const topThemes = [...themeCounts.entries()]
    .sort((a, b) => b[1] - a[1] || a[0].localeCompare(b[0], "fr"))
    .slice(0, 3)
    .map(([theme]) => theme);

  const tasksDone = data.tasks.filter((t) => t.status === "fait");

  const summaryStats: SummaryStats = {
    activities_count: activeActivities.length,
    attended_count: attendedActivities.length,
    photos_count: photoUrls.length,
    journal_entries_count: data.journalEntries.length,
    tasks_done_count: tasksDone.length,
    tasks_total_count: data.tasks.length,
    circle_members_count: memberNames.length,
    top_themes: topThemes,
  };

  const title = clampTitle(`Carnet du mois de ${monthLabel} : ${recipientName}`);
  const subtitle = `Souvenirs partagés autour de ${recipientName}`;

  const introParagraph = buildIntroParagraph(recipientName, monthLabel, memberNames);
  const activitiesParagraph = buildActivitiesParagraph(
    recipientName,
    activeActivities,
    attendedActivities,
    topThemes,
    photoUrls.length,
  );
  const journalParagraph = buildJournalParagraph(recipientName, data.journalEntries);
  const tasksParagraph = buildTasksParagraph(data.tasks, tasksDone);
  const closingParagraph = buildClosingParagraph(recipientName, memberNames.length);

  const highlights: RecapHighlight[] = [];
  for (const activity of attendedActivities.slice(0, 4)) {
    const note = cleanText(activity.attendanceNote);
    const place = cleanText(activity.location);
    const detailParts = [
      shortDate(activity.startsAt),
      place,
      note,
    ].filter(Boolean);
    highlights.push({
      label: cleanText(activity.title) || "Activité partagée",
      detail: detailParts.join(" : "),
    });
  }
  for (const entry of data.journalEntries.slice(0, 3)) {
    const moodPart = cleanText(entry.mood) ? `Humeur : ${cleanText(entry.mood)}` : "";
    const mealPart = cleanText(entry.meal) ? `Repas : ${cleanText(entry.meal)}` : "";
    const contentPart = cleanText(entry.content);
    const detail = [moodPart, mealPart, contentPart].filter(Boolean).join(". ");
    if (detail) {
      highlights.push({
        label: `Nouvelle du ${shortDate(entry.entryDate)}`,
        detail,
      });
    }
  }
  for (const task of tasksDone.slice(0, 3)) {
    const note = cleanText(task.note);
    highlights.push({
      label: cleanText(task.title) || "Tâche réalisée",
      detail: note || "Accomplie avec le cercle.",
    });
  }

  return {
    title,
    subtitle,
    summaryStats,
    introParagraph,
    activitiesParagraph,
    journalParagraph,
    tasksParagraph,
    closingParagraph,
    highlights,
    photoUrls,
  };
}

function buildIntroParagraph(
  recipientName: string,
  monthLabel: string,
  memberNames: string[],
): string {
  if (memberNames.length === 0) {
    return `Ce carnet rassemble les moments vécus par ${recipientName} en ${monthLabel}, pour garder une trace simple et chaleureuse de ce mois.`;
  }
  return `En ${monthLabel}, ${formatList(memberNames)} ont accompagné ${recipientName} au fil du mois. Ce carnet réunit les souvenirs, les nouvelles et l'entraide du cercle familial.`;
}

function buildActivitiesParagraph(
  recipientName: string,
  activeActivities: RecapActivity[],
  attendedActivities: RecapActivity[],
  topThemes: string[],
  photosCount: number,
): string {
  if (activeActivities.length === 0) {
    return `Aucune sortie ni atelier n'a été enregistré ce mois-ci pour ${recipientName}. Les prochaines propositions du cercle permettront de préparer de nouveaux moments partagés.`;
  }

  const totalText = activeActivities.length === 1
    ? "1 activité a été prévue"
    : `${activeActivities.length} activités ont été prévues`;

  const attendedTitles = attendedActivities.map((a) => cleanText(a.title)).filter(Boolean).slice(0, 3);
  const attendedText = attendedActivities.length === 0
    ? "Aucune présence n'a encore été pointée sur la période."
    : attendedActivities.length === 1
    ? `${recipientName} a participé à ${attendedTitles[0] ?? "une activité"}.`
    : `${recipientName} a pris part à ${attendedActivities.length} rendez-vous, dont ${formatList(attendedTitles)}.`;

  const themeText = topThemes.length > 0
    ? ` Les thèmes les plus présents étaient ${formatList(topThemes)}.`
    : "";

  const photoText = photosCount === 1
    ? " Une photo souvenir accompagne ce mois."
    : photosCount > 1
    ? ` ${photosCount} photos souvenirs accompagnent ce mois.`
    : "";

  const firstNote = attendedActivities.map((a) => cleanText(a.attendanceNote)).find(Boolean);
  const noteText = firstNote ? ` Mot retenu sur place : "${firstNote}".` : "";

  return `${totalText} ce mois-ci. ${attendedText}${themeText}${photoText}${noteText}`.trim();
}

function buildJournalParagraph(
  recipientName: string,
  entries: RecapJournalEntry[],
): string {
  if (entries.length === 0) {
    return `Le journal EHPAD n'a pas reçu de nouvelle publiée sur ce mois. Les prochains messages de l'équipe viendront enrichir le carnet suivant.`;
  }

  const countText = entries.length === 1
    ? "1 nouvelle a été partagée dans le journal EHPAD"
    : `${entries.length} nouvelles ont été partagées dans le journal EHPAD`;

  const moods = [...new Set(entries.map((e) => cleanText(e.mood)).filter(Boolean))];
  const moodText = moods.length > 0
    ? ` Les humeurs notées pour ${recipientName} évoquent un quotidien ${formatList(moods)}.`
    : "";

  const latest = entries[entries.length - 1];
  const latestContent = cleanText(latest.content);
  const latestText = latestContent
    ? ` Extrait du ${shortDate(latest.entryDate)} : "${latestContent}".`
    : "";

  return `${countText}.${moodText}${latestText}`.trim();
}

function buildTasksParagraph(
  allTasks: RecapTask[],
  tasksDone: RecapTask[],
): string {
  if (allTasks.length === 0) {
    return "Aucune tâche n'a été enregistrée dans le planning du mois.";
  }

  const doneCountText = tasksDone.length === 0
    ? "Aucune tâche n'a encore été clôturée"
    : tasksDone.length === 1
    ? "1 tâche a été accomplie"
    : `${tasksDone.length} tâches ont été accomplies`;

  const totalText = allTasks.length === 1
    ? "sur 1 prévue au planning"
    : `sur ${allTasks.length} prévues au planning`;

  const doneTitles = tasksDone.map((t) => cleanText(t.title)).filter(Boolean).slice(0, 3);
  const detailText = doneTitles.length > 0
    ? ` Le cercle a notamment mené : ${formatList(doneTitles)}.`
    : "";

  return `${doneCountText} ${totalText}.${detailText}`.trim();
}

function buildClosingParagraph(recipientName: string, circleMembersCount: number): string {
  if (circleMembersCount > 0) {
    return `Merci à tout le cercle pour sa présence régulière aux côtés de ${recipientName}. Rendez-vous le mois prochain pour de nouveaux souvenirs.`;
  }
  return `Ce carnet reste disponible à tout moment pour retrouver les repères de ${recipientName} et préparer le mois suivant.`;
}
