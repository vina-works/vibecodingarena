"""Tests de l'import des activités. Aucune donnée réelle : le classeur est fabriqué ici.

Lancer : python -m unittest discover -s tool/import_activities
"""
import datetime
import os
import re
import tempfile
import unittest
import zipfile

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


def _xml_escape(text):
    return text.replace('&', '&amp;').replace('<', '&lt;').replace('>', '&gt;')


def _sheet(columns, rows):
    out = ['<?xml version="1.0" encoding="UTF-8"?>',
           '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData>']
    for n, row in enumerate([columns] + rows, start=1):
        out.append(f'<row r="{n}">')
        for i, value in enumerate(row):
            if value is None:
                continue
            out.append(f'<c r="{_col(i)}{n}" t="inlineStr"><is><t>{_xml_escape(str(value))}</t></is></c>')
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


def org(id, nom='Mairie Exemple', type='mairie', adresse='1 place de la Mairie', cp='00000', commune='Exemple-sur-Test'):
    return [id, nom, type, adresse, cp, commune]


def act(id, **kw):
    row = {c: None for c in ACT_COLUMNS}
    row.update(id=id, organisation_id='MAIRIE-00001', made_by_simone='Non', titre='Thé dansant',
               description='Après-midi dansant', theme='culture_spectacle', score_seniors='3',
               date_debut='2026-12-20', date_fin='2026-12-20', heure_debut='15:00', recurrence='ponctuel',
               dates_texte='Dimanche 20 décembre, 15h00', lieu='Salle des fêtes',
               commune='Exemple-sur-Test', statut='programme', doublon_de=id)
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
        result = run([org('MAIRIE-00001')], [
            act('OA-1'),
            act('OA-2', score_seniors='1'),
            act('OA-3', doublon_de='OA-1'),
        ])
        self.assertEqual([a['external_id'] for a in result.activities], ['OA-1'])

    def test_un_identifiant_repete_dans_la_source_ne_donne_qu_une_activite(self):
        # La source répète parfois la même ligne (même id, même doublon_de) : un seul
        # external_id par activité, sinon l'import se contredit lui-même.
        result = run([org('MAIRIE-00001')], [act('OA-1'), act('OA-1'), act('OA-2')])
        self.assertEqual([a['external_id'] for a in result.activities], ['OA-1', 'OA-2'])
        self.assertEqual(result.skipped['doublon'], 1)

    def test_saute_les_modeles_du_catalogue_et_les_activites_sans_date_ou_terminees(self):
        result = run([org('MAIRIE-00001')], [
            act('MBS-1', statut='modele_catalogue', date_debut=None, date_fin=None),
            act('OA-2', date_debut=None),
            act('OA-3', date_debut='2026-11-01', date_fin='2026-12-05'),
            act('OA-4', date_debut='2026-11-01', date_fin='2026-12-06'),
        ])
        self.assertEqual([a['external_id'] for a in result.activities], ['OA-4'])

    def test_ne_garde_que_les_structures_des_activites_retenues(self):
        result = run([org('MAIRIE-00001'), org('MAIRIE-00002', nom='Mairie inutile')], [act('OA-1')])
        self.assertEqual([o['external_id'] for o in result.organizations], ['MAIRIE-00001'])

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
        result = run([org('A', adresse='1 place de la Mairie', cp='00000', commune='Exemple-sur-Test'),
                      org('B', adresse=None, cp=None, commune=None),
                      org('C', adresse=None, cp='05000', commune='Gap')],
                     [act('1', organisation_id='A'), act('2', organisation_id='B'), act('3', organisation_id='C')])
        address = {o['external_id']: o['address'] for o in result.organizations}
        self.assertEqual(address['A'], '1 place de la Mairie, 00000 Exemple-sur-Test')
        self.assertEqual(address['B'], 'Adresse non communiquée')
        self.assertEqual(address['C'], '05000 Gap')

    def test_theme_en_francais_et_vocabulaire_de_l_app(self):
        themes = {'numerique': 'Numérique', 'atelier_creatif': 'Atelier créatif', 'sport_bien_etre': 'Sport doux',
                  'sortie_voyage': 'Sortie', 'repas_convivialite': 'Repas et convivialité',
                  'culture_spectacle': 'Culture et spectacle', 'sante_prevention': 'Santé et prévention',
                  'intergenerationnel': 'Intergénérationnel', 'soiree_festive': 'Soirée festive',
                  'emploi_formation': 'Emploi et formation', 'autre': 'Autre'}
        acts = [act(f'T{i}', theme=code) for i, code in enumerate(themes)]
        result = run([org('MAIRIE-00001')], acts)
        self.assertEqual([a['theme'] for a in result.activities], list(themes.values()))

    def test_theme_inconnu_devient_autre(self):
        result = run([org('MAIRIE-00001')], [act('OA-1', theme='inconnu')])
        self.assertEqual(result.activities[0]['theme'], 'Autre')

    def test_dates_separees_ecrites_dans_la_description(self):
        # « 14 septembre et 31 décembre » n'est pas une activité continue : la source ne
        # garde que la première et la dernière date. Le texte des dates est conservé.
        a = run([org('MAIRIE-00001')], [
            act('1', recurrence='plusieurs_dates', dates_texte='14 septembre et 31 décembre'),
            act('2', recurrence='plusieurs_dates', dates_texte='12 et 19 décembre', description=None),
            act('3', recurrence='ponctuel', dates_texte='Dimanche 20 décembre, 15h00'),
        ]).activities
        self.assertEqual(a[0]['description'], 'Après-midi dansant\n\nDates : 14 septembre et 31 décembre')
        self.assertEqual(a[1]['description'], 'Dates : 12 et 19 décembre')
        self.assertEqual(a[2]['description'], 'Après-midi dansant')

    def test_horaires_avec_heure(self):
        a = run([org('MAIRIE-00001')], [act('OA-1', date_debut='2026-12-20', date_fin='2026-12-20',
                                          heure_debut='15:00')]).activities[0]
        self.assertEqual(a['starts_at'], '2026-12-20 15:00:00')
        self.assertEqual(a['ends_at'], '2026-12-20 15:00:00')

    def test_horaires_sans_heure_couvrent_la_journee(self):
        a = run([org('MAIRIE-00001')], [act('OA-1', date_debut='2026-12-20', date_fin='2026-12-22',
                                          heure_debut=None)]).activities[0]
        self.assertEqual(a['starts_at'], '2026-12-20 00:00:00')
        self.assertEqual(a['ends_at'], '2026-12-22 23:59:59')

    def test_horaires_avec_heure_sur_plusieurs_jours(self):
        a = run([org('MAIRIE-00001')], [act('OA-1', date_debut='2026-12-20', date_fin='2026-12-22',
                                          heure_debut='10:30')]).activities[0]
        self.assertEqual(a['starts_at'], '2026-12-20 10:30:00')
        self.assertEqual(a['ends_at'], '2026-12-22 23:59:59')

    def test_lieu(self):
        result = run([org('MAIRIE-00001', nom='Mairie Exemple')], [
            act('1', lieu='Salle des fêtes', commune='Exemple-sur-Test'),
            act('2', lieu=None, commune='Gap'),
            act('3', lieu=None, commune=None),
            act('4', lieu='Gap', commune='Gap'),
        ])
        self.assertEqual([a['location'] for a in result.activities],
                         ['Salle des fêtes, Exemple-sur-Test', 'Gap', 'Mairie Exemple', 'Gap'])

    def test_titre_trop_court_ou_trop_long(self):
        result = run([org('MAIRIE-00001')], [act('1', titre='A'), act('2', titre='x' * 130), act('3', titre=None)])
        self.assertEqual([a['external_id'] for a in result.activities], ['2'])
        self.assertEqual(len(result.activities[0]['title']), 120)
        self.assertEqual(result.skipped['titre invalide'], 2)

    def test_bornes_de_la_base_gardees(self):
        long_id = 'X' * 130
        result = run(
            [org('A', nom='A'), org('B', nom=None)],
            [act('1', organisation_id='A', lieu='x', commune=None),
             act('2', organisation_id='B', lieu=None, commune=None),
             act(long_id, organisation_id='A')])
        # Nom d'une lettre : repli sur l'identifiant. Lieu d'une lettre : repli sur le nom de la structure,
        # lui-même replié sur l'identifiant. Identifiant trop long : ligne sautée.
        self.assertEqual({o['external_id']: o['name'] for o in result.organizations}, {'A': 'A', 'B': 'B'})
        self.assertEqual([a['location'] for a in result.activities], ['A', 'B'])
        self.assertEqual(result.skipped['identifiant trop long'], 1)

    def test_score_illisible_saute_la_ligne(self):
        result = run([org('MAIRIE-00001')], [act('1', score_seniors='n/a'), act('2', score_seniors='3,0'), act('3')])
        self.assertEqual([a['external_id'] for a in result.activities], ['3'])
        self.assertEqual(result.skipped['score illisible'], 2)

    def test_champs_d_import(self):
        a = run([org('MAIRIE-00001')], [act(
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
        a = run([org('MAIRIE-00001')], [act(
            'OA-1', latitude='91', longitude='abc', tarif_type='offert', prix_eur='-3',
            lien_inscription='javascript:alert(1)', source_url='ftp://x.test/a')]).activities[0]
        for key in ('latitude', 'longitude', 'price_type', 'price_eur', 'registration_url', 'source_url'):
            self.assertIsNone(a[key], key)
        self.assertFalse(a['step_free'])

    def test_activite_annulee(self):
        a = run([org('MAIRIE-00001')], [act('OA-1', statut='annule')]).activities[0]
        self.assertEqual(a['cancelled_at'], a['starts_at'])


class ReadWorkbookTest(unittest.TestCase):
    def test_chaines_partagees_texte_riche_et_colonnes_au_dela_de_z(self):
        # Excel écrit presque toujours des chaînes partagées (t="s"), du texte riche et des colonnes AA...
        shared = ('<?xml version="1.0"?><sst xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
                  '<si><t>id</t></si><si><t>AA</t></si>'
                  '<si><r><t>Thé </t></r><r><t>dansant</t></r><rPh><t>ignoré</t></rPh></si>'
                  '<si><t>ligne 1_x000D_\nligne 2</t></si></sst>')
        sheet = ('<?xml version="1.0"?><worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
                 '<sheetData><row r="1"><c r="A1" t="s"><v>0</v></c><c r="AA1" t="s"><v>1</v></c></row>'
                 '<row r="2"><c r="A2" t="s"><v>2</v></c><c r="AA2" t="s"><v>3</v></c></row></sheetData></worksheet>')
        handle, path = tempfile.mkstemp(suffix='.xlsx')
        os.close(handle)
        with zipfile.ZipFile(path, 'w') as z:
            z.writestr('xl/workbook.xml', '<?xml version="1.0"?><workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
                       'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets>'
                       '<sheet name="s" sheetId="1" r:id="rId1"/></sheets></workbook>')
            z.writestr('xl/_rels/workbook.xml.rels', '<?xml version="1.0"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
                       '<Relationship Id="rId1" Target="/xl/worksheets/sheet1.xml"/></Relationships>')
            z.writestr('xl/sharedStrings.xml', shared)
            z.writestr('xl/worksheets/sheet1.xml', sheet)
        try:
            rows = imp.read_workbook(path)['s']
        finally:
            os.remove(path)
        self.assertEqual(rows, [{'id': 'Thé dansant', 'AA': 'ligne 1\nligne 2'}])

    def _write_raw_xlsx(self, files):
        handle, path = tempfile.mkstemp(suffix='.xlsx')
        os.close(handle)
        with zipfile.ZipFile(path, 'w') as z:
            for name, content in files.items():
                z.writestr(name, content)
        return path

    def test_rejette_xml_avec_doctype(self):
        path = self._write_raw_xlsx({
            'xl/workbook.xml': '<?xml version="1.0"?><!DOCTYPE foo><workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheets/></workbook>',
            'xl/_rels/workbook.xml.rels': '<?xml version="1.0"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"/>',
        })
        try:
            with self.assertRaises(ValueError):
                imp.read_workbook(path)
        finally:
            os.remove(path)

    def test_rejette_xml_avec_entity(self):
        path = self._write_raw_xlsx({
            'xl/workbook.xml': '<?xml version="1.0"?><workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheets><sheet name="s" sheetId="1" r:id="rId1" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"/></sheets></workbook>',
            'xl/_rels/workbook.xml.rels': '<?xml version="1.0"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Target="worksheets/sheet1.xml"/></Relationships>',
            'xl/worksheets/sheet1.xml': '<?xml version="1.0"?><!ENTITY xxe SYSTEM "file:///etc/passwd"><worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData/></worksheet>',
        })
        try:
            with self.assertRaises(ValueError):
                imp.read_workbook(path)
        finally:
            os.remove(path)

    def test_rejette_chemin_zip_suspect_dans_relations(self):
        path = self._write_raw_xlsx({
            'xl/workbook.xml': '<?xml version="1.0"?><workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets><sheet name="s" sheetId="1" r:id="rId1"/></sheets></workbook>',
            'xl/_rels/workbook.xml.rels': '<?xml version="1.0"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Target="../../etc/passwd"/></Relationships>',
        })
        try:
            with self.assertRaises(ValueError):
                imp.read_workbook(path)
        finally:
            os.remove(path)

    def test_rejette_chemin_zip_absolu_dans_archive(self):
        path = self._write_raw_xlsx({
            'xl/workbook.xml': '<?xml version="1.0"?><workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheets/></workbook>',
            'xl/_rels/workbook.xml.rels': '<?xml version="1.0"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"/>',
            '/xl/sharedStrings.xml': '<?xml version="1.0"?><sst xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"/>',
        })
        try:
            with self.assertRaises(ValueError):
                imp.read_workbook(path)
        finally:
            os.remove(path)

    def test_rejette_entree_xml_trop_volumineuse(self):
        path = make_workbook([org('MAIRIE-00001')], [act('OA-1')])
        old_limit = imp.MAX_XML_BYTES
        imp.MAX_XML_BYTES = 100
        try:
            with self.assertRaises(ValueError):
                imp.read_workbook(path)
        finally:
            imp.MAX_XML_BYTES = old_limit
            os.remove(path)

class SqlTest(unittest.TestCase):
    def setUp(self):
        self.sql = imp.to_sql(run([org('MAIRIE-00001', nom="Mairie d'Aix")], [act('OA-1', titre="L'heure du thé")]))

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
        self.assertIn("(select id from public.organizations where external_id = 'MAIRIE-00001')", self.sql)

    def test_aucune_image_dans_les_photos(self):
        # `photos` est la galerie publiée après l'activité, pas une affiche.
        self.assertNotIn('photos', self.sql)

    def test_antislash_et_sauts_de_ligne_restent_litteraux(self):
        sql = imp.to_sql(run([org('MAIRIE-00001')], [act('OA-9', titre=r'Thé\ et \n', description='ligne 1\nligne 2 ; drop table x;--')]))
        self.assertIn(r"'Thé\ et \n'", sql)
        self.assertIn("'ligne 1\nligne 2 ; drop table x;--'", sql)
        self.assertIn('set local standard_conforming_strings = on;', sql)

    def test_pas_de_update_ni_delete_sans_where(self):
        lowered = self.sql.lower()
        self.assertNotIn('delete from', lowered)
        self.assertIsNone(re.search(r'^\s*update\s', lowered, re.M))


if __name__ == '__main__':
    unittest.main()
