"""Fabrique le SQL qui charge les activités et structures d'un classeur source (.xlsx).

Le classeur (données réelles : téléphones, e-mails de mairies...) reste hors du dépôt.
Ce script le lit, garde les activités pour les aînés, et écrit un fichier SQL rejouable
(`on conflict (external_id) do update`) en une seule transaction. Il ne se connecte à
aucune base : le SQL se lit, puis s'applique (voir README.md).

Usage :
    python import_activities.py CLASSEUR.xlsx --out import.sql [--today AAAA-MM-JJ] [--min-score 2]

Bibliothèque standard seulement.
"""
import argparse
import collections
import dataclasses
import datetime
import io
import re
import sys
import zipfile
try:
    import defusedxml.ElementTree as ET
except ImportError:
    import xml.etree.ElementTree as ET

NS = '{http://schemas.openxmlformats.org/spreadsheetml/2006/main}'
REL_ID = '{http://schemas.openxmlformats.org/officeDocument/2006/relationships}id'

# Types de la source -> types de public.organizations. `simone` (nous) n'est pas une
# structure partenaire : ses lignes sont sautées.
ORG_TYPES = {
    'association': 'association', 'ccas': 'ccas', 'mairie': 'mairie',
    'ehpad_residence': 'ehpad', 'office_tourisme': 'office_tourisme', 'collectivite': 'collectivite',
    'lieu_culturel': 'lieu_culturel', 'mediatheque': 'mediatheque', 'service_public': 'autre',
    'autre': 'autre',
}

# Thèmes de la source -> libellés français. Quatre reprennent le vocabulaire déjà
# employé par l'app (activityThemes), pour que les filtres et les suggestions les trouvent.
THEMES = {
    'numerique': 'Numérique',
    'atelier_creatif': 'Atelier créatif',
    'sport_bien_etre': 'Sport doux',
    'sortie_voyage': 'Sortie',
    'repas_convivialite': 'Repas et convivialité',
    'culture_spectacle': 'Culture et spectacle',
    'sante_prevention': 'Santé et prévention',
    'intergenerationnel': 'Intergénérationnel',
    'soiree_festive': 'Soirée festive',
    'emploi_formation': 'Emploi et formation',
    'autre': 'Autre',
}

PRICE_TYPES = ('gratuit', 'payant', 'a_preciser')
NO_ADDRESS = 'Adresse non communiquée'
MAX_ID = 120  # borne de external_id en base
MAX_XML_BYTES = 50 * 1024 * 1024  # borne par entrée XML contre les zip bombs
FORBIDDEN_XML_DECL = re.compile(rb'<!\s*(?:DOCTYPE|ENTITY)\b', re.IGNORECASE)
URL = re.compile(r'^https?://')
HOUR = re.compile(r'^([01]?\d|2[0-3]):([0-5]\d)$')
CONTROL = re.compile(r'[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]')
DTD_OR_ENTITY = re.compile(r'<!\s*(?:DOCTYPE|ENTITY)\b', re.IGNORECASE)


@dataclasses.dataclass
class ImportResult:
    organizations: list
    activities: list
    skipped: collections.Counter


ESCAPE = re.compile(r'_x([0-9A-Fa-f]{4})_')


def _si_text(element):
    """Texte d'une chaîne Excel : `<t>` direct ou morceaux de texte riche `<r><t>`.

    Les `<rPh>` (lecture phonétique) ne sont pas du texte affiché : on les saute.
    Excel écrit aussi les caractères de contrôle en `_x000D_`.
    """
    parts = []
    for child in element:
        if child.tag == NS + 't':
            parts.append(child.text or '')
        elif child.tag == NS + 'r':
            parts.extend(t.text or '' for t in child.findall(NS + 't'))
    return ESCAPE.sub(lambda m: chr(int(m.group(1), 16)), ''.join(parts))


def _column_index(ref):
    n = 0
    for c in re.match(r'[A-Z]+', ref).group():
        n = n * 26 + ord(c) - 64
    return n - 1


def _validate_zip_path(member):
    """Rejette les chemins absolus ou sortant de l'archive zip."""
    if not member or member.startswith(('/', '\\')) or '\\' in member or ':' in member:
        raise ValueError(f'Chemin zip invalide : {member!r}')
    parts = member.split('/')
    if any(part in ('', '.', '..') for part in parts):
        raise ValueError(f'Chemin zip invalide : {member!r}')


def _read_xml_bytes(z, member):
    """Lit une entrée XML du zip en bornant sa taille et en bloquant DOCTYPE/ENTITY."""
    _validate_zip_path(member)
    info = z.getinfo(member)
    if info.file_size > MAX_XML_BYTES:
        raise ValueError(f'Entrée XML trop volumineuse ({member}) : {info.file_size} octets')
    with z.open(info) as f:
        data = f.read(MAX_XML_BYTES + 1)
    if len(data) > MAX_XML_BYTES:
        raise ValueError(f'Entrée XML trop volumineuse ({member}) : au-delà de {MAX_XML_BYTES} octets')
    if FORBIDDEN_XML_DECL.search(data):
        raise ValueError(f'Déclaration XML interdite (DOCTYPE ou ENTITY) dans {member}')
    return data


def _parse_xml(z, member):
    return ET.fromstring(_read_xml_bytes(z, member))
def read_workbook(path):
    """Renvoie {nom de feuille: [ligne en dict]} ; une cellule vide vaut None."""
    with zipfile.ZipFile(path) as z:
        for info in z.infolist():
            name = info.filename.rstrip('/') if info.is_dir() else info.filename
            _validate_zip_path(name)
        shared = []
        if 'xl/sharedStrings.xml' in z.namelist():
            shared_data = _read_xml_bytes(z, 'xl/sharedStrings.xml')
            for _, el in ET.iterparse(io.BytesIO(shared_data)):
                if el.tag == NS + 'si':
                    shared.append(_si_text(el))
                    el.clear()
        rels = {r.get('Id'): r.get('Target') for r in _parse_xml(z, 'xl/_rels/workbook.xml.rels')}
        workbook = {}
        for sheet in _parse_xml(z, 'xl/workbook.xml').find(NS + 'sheets'):
            raw_target = rels[sheet.get(REL_ID)]
            if not raw_target or '\\' in raw_target or ':' in raw_target:
                raise ValueError(f'Cible de relation invalide : {raw_target!r}')
            target = raw_target.lstrip('/')
            _validate_zip_path(target)
            member = target if target.startswith('xl/') else 'xl/' + target
            _validate_zip_path(member)
            rows = []
            sheet_data = _read_xml_bytes(z, member)
            for _, el in ET.iterparse(io.BytesIO(sheet_data)):
                if el.tag != NS + 'row':
                    continue
                cells = {}
                for c in el.findall(NS + 'c'):
                    kind, v = c.get('t'), c.find(NS + 'v')
                    if kind == 'inlineStr':
                        value = _si_text(c.find(NS + 'is') if c.find(NS + 'is') is not None else c)
                    elif v is None:
                        continue
                    elif kind == 's':
                        value = shared[int(v.text)]
                    else:
                        value = v.text
                    cells[_column_index(c.get('r'))] = value
                el.clear()
                rows.append(cells)
            header = rows[0] if rows else {}
            names = {i: name for i, name in header.items()}
            workbook[sheet.get('name')] = [
                {names[i]: _clean(v) for i, v in row.items() if i in names}
                for row in rows[1:] if row
            ]
        return workbook


def _clean(value):
    if value is None:
        return None
    value = value.replace('\r\n', '\n').replace('\r', '\n')
    value = CONTROL.sub('', value).strip()
    return value or None


def _number(value, low, high):
    try:
        n = float(value)
    except (TypeError, ValueError):
        return None
    return n if low <= n <= high else None


def _url(value):
    return value if value and len(value) <= 500 and URL.match(value) else None


def _address(row):
    parts = [row.get('adresse')]
    town = ' '.join(p for p in (row.get('code_postal'), row.get('commune')) if p)
    parts.append(town or None)
    text = ', '.join(p for p in parts if p)
    return (text or NO_ADDRESS)[:200]


def _location(row, org_name):
    """Lieu de l'activité, borné comme la base (2 à 200 caractères).

    Sans lieu exploitable, on prend le nom de la structure (ou son identifiant).
    """
    place, town = row.get('lieu'), row.get('commune')
    parts = [place] if place else []
    if town and (not place or town.casefold() != place.casefold()):
        parts.append(town)
    text = ', '.join(parts)
    return (text if len(text) >= 2 else org_name)[:200]


def _org_name(org):
    name = org.get('nom') or ''
    return (name if len(name) >= 2 else org['id'])[:120]


def _date(value):
    try:
        return datetime.date.fromisoformat(value) if value else None
    except ValueError:
        return None


def build_import(workbook, today, min_score=2):
    orgs = {r['id']: r for r in workbook['organizations'] if r.get('id')}
    skipped = collections.Counter()
    activities, used, seen = [], {}, set()

    for row in workbook['activities']:
        ident = row.get('id')
        if not ident:
            continue
        if len(ident) > MAX_ID:
            skipped['identifiant trop long'] += 1
            continue
        # La source répète parfois la même ligne (même id) : la première fait foi.
        if ident in seen:
            skipped['doublon'] += 1
            continue
        seen.add(ident)
        if row.get('doublon_de') not in (None, ident):
            skipped['doublon'] += 1
            continue
        raw_score = row.get('score_seniors') or '0'
        if not re.fullmatch(r'\d+(?:\.0+)?', raw_score):
            skipped['score illisible'] += 1
            continue
        if int(float(raw_score)) < min_score:
            skipped['pas pour les aînés'] += 1
            continue
        if row.get('statut') == 'modele_catalogue':
            skipped['modèle du catalogue'] += 1
            continue
        start = _date(row.get('date_debut'))
        if start is None:
            skipped['sans date'] += 1
            continue
        end = _date(row.get('date_fin')) or start
        if end < start:
            end = start
        if end < today:
            skipped['terminée'] += 1
            continue
        title = row.get('titre') or ''
        if len(title) < 2:
            skipped['titre invalide'] += 1
            continue
        org = orgs.get(row.get('organisation_id'))
        if org is None:
            skipped['structure inconnue'] += 1
            continue
        if len(org['id']) > MAX_ID:
            skipped['identifiant trop long'] += 1
            continue
        if org.get('type') not in ORG_TYPES:
            skipped['structure ' + str(org.get('type'))] += 1
            continue

        hour = row.get('heure_debut')
        hour = f'{int(hour[:hour.index(":")]):02d}:{hour[-2:]}' if hour and HOUR.match(hour) else None
        starts_at = f'{start} {hour}:00' if hour else f'{start} 00:00:00'
        # Sans heure de fin dans la source : une activité d'un jour à heure connue finit
        # à son début ; sinon elle couvre jusqu'à la fin de la dernière journée.
        ends_at = starts_at if hour and end == start else f'{end} 23:59:59'

        # Plusieurs dates séparées : la source ne garde que la première et la dernière.
        # On écrit donc ses dates en toutes lettres plutôt que d'en faire une durée continue.
        description = row.get('description') or ''
        if row.get('recurrence') not in (None, 'ponctuel') and row.get('dates_texte'):
            description = f"{description}\n\nDates : {row['dates_texte']}" if description else f"Dates : {row['dates_texte']}"

        price_type = row.get('tarif_type') if row.get('tarif_type') in PRICE_TYPES else None
        activities.append({
            'external_id': ident,
            'organization_external_id': org['id'],
            'title': title[:120],
            'description': description,
            'starts_at': starts_at,
            'ends_at': ends_at,
            'location': _location(row, _org_name(org)),
            'capacity': None,
            'theme': THEMES.get(row.get('theme'), 'Autre'),
            'step_free': row.get('accessible_pmr') == 'Oui',
            'cancelled_at': starts_at if row.get('statut') == 'annule' else None,
            'price_type': price_type,
            'price_eur': _number(row.get('prix_eur'), 0, 1e9),
            'latitude': _number(row.get('latitude'), -90, 90),
            'longitude': _number(row.get('longitude'), -180, 180),
            'registration_url': _url(row.get('lien_inscription')),
            'source_url': _url(row.get('source_url')),
        })
        used[org['id']] = org

    organizations = [
        {'external_id': o['id'], 'name': _org_name(o),
         'type': ORG_TYPES[o['type']], 'address': _address(o)}
        for o in used.values()
    ]
    return ImportResult(organizations, activities, skipped)


def _sql(value):
    if value is None:
        return 'null'
    if isinstance(value, bool):
        return 'true' if value else 'false'
    if isinstance(value, (int, float)):
        return repr(value)
    return "'" + value.replace("'", "''") + "'"


def _timestamp(value):
    return 'null' if value is None else f"timestamp '{value}' at time zone 'Europe/Paris'"


def to_sql(result):
    lines = ['begin;', 'set local standard_conforming_strings = on;', '']
    for o in result.organizations:
        lines.append(
            'insert into public.organizations (external_id, name, type, address) values '
            f"({_sql(o['external_id'])}, {_sql(o['name'])}, {_sql(o['type'])}, {_sql(o['address'])}) "
            'on conflict (external_id) do update set '
            'name = excluded.name, type = excluded.type, address = excluded.address;')
    lines.append('')
    for a in result.activities:
        organization = ("(select id from public.organizations where external_id = "
                        f"{_sql(a['organization_external_id'])})")
        lines.append(
            'insert into public.activities (external_id, organization_id, title, description, starts_at, '
            'ends_at, location, capacity, theme, step_free, cancelled_at, price_type, price_eur, latitude, '
            'longitude, registration_url, source_url) values ('
            + ', '.join([
                _sql(a['external_id']), organization, _sql(a['title']), _sql(a['description']),
                _timestamp(a['starts_at']), _timestamp(a['ends_at']), _sql(a['location']),
                _sql(a['capacity']), _sql(a['theme']), _sql(a['step_free']), _timestamp(a['cancelled_at']),
                _sql(a['price_type']), _sql(a['price_eur']), _sql(a['latitude']), _sql(a['longitude']),
                _sql(a['registration_url']), _sql(a['source_url']),
            ])
            + ') on conflict (external_id) do update set '
            'title = excluded.title, description = excluded.description, starts_at = excluded.starts_at, '
            'ends_at = excluded.ends_at, location = excluded.location, theme = excluded.theme, '
            'step_free = excluded.step_free, cancelled_at = excluded.cancelled_at, '
            'price_type = excluded.price_type, price_eur = excluded.price_eur, latitude = excluded.latitude, '
            'longitude = excluded.longitude, registration_url = excluded.registration_url, '
            'source_url = excluded.source_url;')
    lines += ['', 'commit;', '']
    return '\n'.join(lines)


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    parser.add_argument('workbook')
    parser.add_argument('--out', required=True, help='fichier SQL à écrire (hors du dépôt)')
    parser.add_argument('--today', default=datetime.date.today().isoformat(),
                        help="les activités terminées avant cette date sont sautées (AAAA-MM-JJ)")
    parser.add_argument('--min-score', type=int, default=2, help='score seniors minimal (0 à 3)')
    args = parser.parse_args(argv)

    result = build_import(read_workbook(args.workbook), datetime.date.fromisoformat(args.today), args.min_score)
    with open(args.out, 'w', encoding='utf-8', newline='\n') as f:
        f.write(to_sql(result))
    print(f'{len(result.organizations)} structures, {len(result.activities)} activités -> {args.out}',
          file=sys.stderr)
    for reason, count in result.skipped.most_common():
        print(f'  sautées ({reason}) : {count}', file=sys.stderr)


if __name__ == '__main__':
    main()
