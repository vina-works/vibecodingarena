"""Tests de l'import des activités. Aucune donnée réelle : le classeur est fabriqué ici.

Lancer : python -m unittest discover -s tool/import_activities
"""
import datetime
import os
import re
import tempfile
import unittest
import zipfile
from xml.sax.saxutils import escape

import import_activities as imp

ORG_COLUMNS = ['id', 'nom', 'type', 'adresse', 'code_postal', 'commune']
ACT_COLUMNS = [
    'id', 'organisation_id', 'made_by_simone', 'titre', 'description', 'theme', 'score_seniors',
    'date_debut', 'date_fin', 'heure_debut', 'recurrence', 'dates_texte', 'lieu', 'commune', 'latitude', 'longitude',
    'tarif_type', 'prix_eur', 'lien_inscription', 'accessible_pmr', 'statut', 'source_url', 'doublon_de',
]
TODAY = datetime.date(2026, 12, 6)


def _col(i):
    name = ''
    i += 1
    while i:
        i, r = divmod(i - 1, 26)
        name = chr(65 + r) + name
    return name


def _sheet(columns, rows):
    out = ['<?xml version="1.0" encoding="UTF-8"?>',
           '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData>']
    for n, row in enumerate([columns] + rows, start=1):
        out.append(f'<row r="{n}">')
        for i, value in enumerate(row):
            if value is None:
                continue
            out.append(f'<c r="{_col(i)}{n}" t="inlineStr"><is><t>{escape(str(value))}</t></is></c>')
        out.append('</row>')
    out.append('</sheetData></worksheet>')
    return ''.join(out)


def make_workbook(orgs, acts):
    handle, path = tempfile.mkstemp(suffix='.xlsx')
    os.close(handle)
    sheets = [('organizations', ORG_COLUMNS, orgs), ('activities', ACT_COLUMNS, acts)]
    with zipfile.ZipFile(path, 'w') as z:
        z.writestr('xl/workbook.xml',
                   '<?xml version="1.0"?><workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
                   'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets>'
                   + ''.join(f'<sheet name="{n}" sheetId="{i}" r:id="rId{i}"/>' for i, (n, _, _) in enumerate(sheets, 1))
                   + '</sheets></workbook>')
        z.writestr('xl/_rels/workbook.xml.rels',
                   '<?xml version="1.0"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
                   + ''.join(f'<Relationship Id="rId{i}" Target="worksheets/sheet{i}.xml"/>' for i in range(1, len(sheets) + 1))
                   + '</Relationships>')
        for i, (_, cols, rows) in enumerate(sheets, 1):
            z.writestr(f'xl/worksheets/sheet{i}.xml', _sheet(cols, rows))
    return path


def org(id, nom='Mairie de Veynes', type='mairie', adresse='1 place de la Mairie', cp='05400', commune='Veynes'):
    return [id, nom, type, adresse, cp, commune]


def act(id, **kw):
    row = {c: None for c in ACT_COLUMNS}
    row.update(id=id, organisation_id='MAIRIE-05177', made_by_simone='Non', titre='Thé dansant',
               description='Après-midi dansant', theme='culture_spectacle', score_seniors='3',
               date_debut='2026-12-20', date_fin='2026-12-20', heure_debut='15:00', recurrence='ponctuel',
               dates_texte='Dimanche 20 décembre, 15h00', lieu='Salle des fêtes',
               commune='Veynes', statut='programme', doublon_de=id)
    row.update(kw)
    return [row[c] for c in ACT_COLUMNS]


def run(orgs, acts, today=TODAY):
    path = make_workbook(orgs, acts)
    try:
        wb = imp.read_workbook(path)
    finally:
        os.remove(path)
    return imp.build_import(wb, today)


class ImportTest(unittest.TestCase):
    def test_ne_garde_que_les_activites_pour_seniors_non_doublons(self):
        result = run([org('MAIRIE-05177')], [
            act('OA-1'),
            act('OA-2', score_seniors='1'),
            act('OA-3', doublon_de='OA-1'),
        ])
        self.assertEqual([a['external_id'] for a in result.activities], ['OA-1'])

    def test_un_identifiant_repete_dans_la_source_ne_donne_qu_une_activite(self):
        # La source répète parfois la même ligne (même id, même doublon_de) : un seul
        # external_id par activité, sinon l'import se contredit lui-même.
        result = run([org('MAIRIE-05177')], [act('OA-1'), act('OA-1'), act('OA-2')])
        self.assertEqual([a['external_id'] for a in result.activities], ['OA-1', 'OA-2'])
        self.assertEqual(result.skipped['doublon'], 1)

    def test_saute_les_modeles_du_catalogue_et_les_activites_sans_date_ou_terminees(self):
        result = run([org('MAIRIE-05177')], [
            act('MBS-1', statut='modele_catalogue', date_debut=None, date_fin=None),
            act('OA-2', date_debut=None),
            act('OA-3', date_debut='2026-11-01', date_fin='2026-12-05'),
            act('OA-4', date_debut='2026-11-01', date_fin='2026-12-06'),
        ])
        self.assertEqual([a['external_id'] for a in result.activities], ['OA-4'])

    def test_ne_garde_que_les_structures_des_activites_retenues(self):
        result = run([org('MAIRIE-05177'), org('MAIRIE-99999', nom='Mairie inutile')], [act('OA-1')])
        self.assertEqual([o['external_id'] for o in result.organizations], ['MAIRIE-05177'])

    def test_types_de_structure(self):
        result = run(
            [org('A', type='office_tourisme'), org('B', type='ehpad_residence'), org('C', type='service_public'),
             org('D', type='simone')],
            [act('1', organisation_id='A'), act('2', organisation_id='B'), act('3', organisation_id='C'),
             act('4', organisation_id='D')])
        types = {o['external_id']: o['type'] for o in result.organizations}
        self.assertEqual(types, {'A': 'office_tourisme', 'B': 'ehpad', 'C': 'autre'})
        self.assertEqual(sorted(a['external_id'] for a in result.activities), ['1', '2', '3'])
        self.assertEqual(result.skipped['structure simone'], 1)

    def test_adresse_de_la_structure(self):
        result = run([org('A', adresse='1 place de la Mairie', cp='05400', commune='Veynes'),
                      org('B', adresse=None, cp=None, commune=None),
                      org('C', adresse=None, cp='05000', commune='Gap')],
                     [act('1', organisation_id='A'), act('2', organisation_id='B'), act('3', organisation_id='C')])
        address = {o['external_id']: o['address'] for o in result.organizations}
        self.assertEqual(address['A'], '1 place de la Mairie, 05400 Veynes')
        self.assertEqual(address['B'], 'Adresse non communiquée')
        self.assertEqual(address['C'], '05000 Gap')

    def test_theme_en_francais_et_vocabulaire_de_l_app(self):
        themes = {'numerique': 'Numérique', 'atelier_creatif': 'Atelier créatif', 'sport_bien_etre': 'Sport doux',
                  'sortie_voyage': 'Sortie', 'repas_convivialite': 'Repas et convivialité',
                  'culture_spectacle': 'Culture et spectacle', 'sante_prevention': 'Santé et prévention',
                  'intergenerationnel': 'Intergénérationnel', 'soiree_festive': 'Soirée festive',
                  'emploi_formation': 'Emploi et formation', 'autre': 'Autre'}
        acts = [act(f'T{i}', theme=code) for i, code in enumerate(themes)]
        result = run([org('MAIRIE-05177')], acts)
        self.assertEqual([a['theme'] for a in result.activities], list(themes.values()))

    def test_theme_inconnu_devient_autre(self):
        result = run([org('MAIRIE-05177')], [act('OA-1', theme='inconnu')])
        self.assertEqual(result.activities[0]['theme'], 'Autre')

    def test_dates_separees_ecrites_dans_la_description(self):
        # « 14 septembre et 31 décembre » n'est pas une activité continue : la source ne
        # garde que la première et la dernière date. Le texte des dates est conservé.
        a = run([org('MAIRIE-05177')], [
            act('1', recurrence='plusieurs_dates', dates_texte='14 septembre et 31 décembre'),
            act('2', recurrence='plusieurs_dates', dates_texte='12 et 19 décembre', description=None),
            act('3', recurrence='ponctuel', dates_texte='Dimanche 20 décembre, 15h00'),
        ]).activities
        self.assertEqual(a[0]['description'], 'Après-midi dansant\n\nDates : 14 septembre et 31 décembre')
        self.assertEqual(a[1]['description'], 'Dates : 12 et 19 décembre')
        self.assertEqual(a[2]['description'], 'Après-midi dansant')

    def test_horaires_avec_heure(self):
        a = run([org('MAIRIE-05177')], [act('OA-1', date_debut='2026-12-20', date_fin='2026-12-20',
                                          heure_debut='15:00')]).activities[0]
        self.assertEqual(a['starts_at'], '2026-12-20 15:00:00')
        self.assertEqual(a['ends_at'], '2026-12-20 15:00:00')

    def test_horaires_sans_heure_couvrent_la_journee(self):
        a = run([org('MAIRIE-05177')], [act('OA-1', date_debut='2026-12-20', date_fin='2026-12-22',
                                          heure_debut=None)]).activities[0]
        self.assertEqual(a['starts_at'], '2026-12-20 00:00:00')
        self.assertEqual(a['ends_at'], '2026-12-22 23:59:59')

    def test_horaires_avec_heure_sur_plusieurs_jours(self):
        a = run([org('MAIRIE-05177')], [act('OA-1', date_debut='2026-12-20', date_fin='2026-12-22',
                                          heure_debut='10:30')]).activities[0]
        self.assertEqual(a['starts_at'], '2026-12-20 10:30:00')
        self.assertEqual(a['ends_at'], '2026-12-22 23:59:59')

    def test_lieu(self):
        result = run([org('MAIRIE-05177', nom='Mairie de Veynes')], [
            act('1', lieu='Salle des fêtes', commune='Veynes'),
            act('2', lieu=None, commune='Gap'),
            act('3', lieu=None, commune=None),
            act('4', lieu='Gap', commune='Gap'),
        ])
        self.assertEqual([a['location'] for a in result.activities],
                         ['Salle des fêtes, Veynes', 'Gap', 'Mairie de Veynes', 'Gap'])

    def test_titre_trop_court_ou_trop_long(self):
        result = run([org('MAIRIE-05177')], [act('1', titre='A'), act('2', titre='x' * 130), act('3', titre=None)])
        self.assertEqual([a['external_id'] for a in result.activities], ['2'])
        self.assertEqual(len(result.activities[0]['title']), 120)
        self.assertEqual(result.skipped['titre invalide'], 2)

    def test_champs_d_import(self):
        a = run([org('MAIRIE-05177')], [act(
            'OA-1', latitude='44.53', longitude='5.82', tarif_type='payant', prix_eur='12.5',
            lien_inscription='https://exemple.test/inscription', accessible_pmr='Oui',
            source_url='https://exemple.test/agenda/1')]).activities[0]
        self.assertEqual((a['latitude'], a['longitude']), (44.53, 5.82))
        self.assertEqual((a['price_type'], a['price_eur']), ('payant', 12.5))
        self.assertEqual(a['registration_url'], 'https://exemple.test/inscription')
        self.assertEqual(a['source_url'], 'https://exemple.test/agenda/1')
        self.assertTrue(a['step_free'])
        self.assertIsNone(a['capacity'])

    def test_champs_d_import_invalides_deviennent_vides(self):
        a = run([org('MAIRIE-05177')], [act(
            'OA-1', latitude='91', longitude='abc', tarif_type='offert', prix_eur='-3',
            lien_inscription='javascript:alert(1)', source_url='ftp://x.test/a')]).activities[0]
        for key in ('latitude', 'longitude', 'price_type', 'price_eur', 'registration_url', 'source_url'):
            self.assertIsNone(a[key], key)
        self.assertFalse(a['step_free'])

    def test_activite_annulee(self):
        a = run([org('MAIRIE-05177')], [act('OA-1', statut='annule')]).activities[0]
        self.assertEqual(a['cancelled_at'], a['starts_at'])

    def test_aucune_image_dans_les_photos(self):
        # `photos` est la galerie publiée après l'activité, pas une affiche.
        a = run([org('MAIRIE-05177')], [act('OA-1')]).activities[0]
        self.assertNotIn('photos', a)


class SqlTest(unittest.TestCase):
    def setUp(self):
        self.sql = imp.to_sql(run([org('MAIRIE-05177', nom="Mairie d'Aix")], [act('OA-1', titre="L'heure du thé")]))

    def test_une_seule_transaction(self):
        self.assertTrue(self.sql.lstrip().startswith('begin;'))
        self.assertTrue(self.sql.rstrip().endswith('commit;'))

    def test_rejouable(self):
        self.assertEqual(self.sql.count('on conflict (external_id) do update'), 2)

    def test_apostrophes_doublees_et_heure_de_paris(self):
        self.assertIn("'L''heure du thé'", self.sql)
        self.assertIn("'Mairie d''Aix'", self.sql)
        self.assertIn("timestamp '2026-12-20 15:00:00' at time zone 'Europe/Paris'", self.sql)

    def test_activite_rattachee_a_sa_structure_par_identifiant_externe(self):
        self.assertIn("(select id from public.organizations where external_id = 'MAIRIE-05177')", self.sql)

    def test_pas_de_update_ni_delete_sans_where(self):
        lowered = self.sql.lower()
        self.assertNotIn('delete from', lowered)
        self.assertIsNone(re.search(r'^\s*update\s', lowered, re.M))


if __name__ == '__main__':
    unittest.main()
