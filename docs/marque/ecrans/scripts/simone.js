/* Simone, comportements des maquettes (aucune dépendance).
   - ?theme=clair|sombre|contraste et ?cadre=1 (galerie) ; ?fiche=<prénom> ouvre une fiche.
   - Prénom-lien [data-personne] : ouvre la fiche « Qui est-ce ? » (feuille du bas).
   - Bouton [data-ecouter] : lit l'écran à voix haute (Web Speech API, fr-FR).
   - Puces d'équité [data-equite] : allument la part d'un aidant dans les jauges.
   - Groupes [data-choix] : un seul bouton pressé à la fois.
   Côté Flutter : la fiche = showModalBottomSheet, Écouter = flutter_tts. */
(function () {
  "use strict";
  var html = document.documentElement;
  var q = new URLSearchParams(location.search);
  if (q.get("theme")) html.dataset.theme = q.get("theme");
  if (q.get("cadre")) html.dataset.cadre = "1";

  var base = (document.currentScript && document.currentScript.src) ? document.currentScript.src.replace(/scripts\/simone\.js.*$/, "") : "../";
  var ICONES = base + "icones/icones.svg#";
  function icone(id, cls) {
    return '<svg class="icone ' + (cls || "") + '" aria-hidden="true"><use href="' + ICONES + id + '"/></svg>';
  }

  /* Le cercle de Robert. « pourAine » et « desc » sont écrits du point de vue de
     l'aîné, au « vous » (règle du DS). « pourFamille » et « descFamille » sont
     lus par les aidants : à la troisième personne. Sans « descFamille », la
     description ne s'adresse à personne et sert aux deux. */
  var CERCLE = {
    robert:  { nom: "Robert",  pourAine: "c'est vous", pourFamille: "84 ans, Lyon 3e", desc: "Il habite seul à Lyon, dans le 3e. Il aime le jardin et la belote." },
    antoine: { nom: "Antoine", pourAine: "votre fils", pourFamille: "le fils de Robert", desc: "Il a 52 ans. Il habite à Lyon, à dix minutes. Il fait vos courses le mardi.", descFamille: "Il a 52 ans. Il habite à Lyon, à dix minutes. Il fait les courses de Robert le mardi." },
    kate:    { nom: "Kate",    pourAine: "votre fille", pourFamille: "la fille de Robert", desc: "Elle a 49 ans. Elle habite à Paris. Elle vous appelle le dimanche.", descFamille: "Elle a 49 ans. Elle habite à Paris. Elle appelle Robert le dimanche." },
    maxime:  { nom: "Maxime",  pourAine: "votre petit-fils, le fils d'Antoine", pourFamille: "le petit-fils de Robert", desc: "Il a 26 ans. C'est lui qui vous emmène à l'atelier jardin, jeudi.", descFamille: "Il a 26 ans. C'est lui qui emmène Robert à l'atelier jardin, jeudi." },
    alyah:   { nom: "Alyah",   pourAine: "votre petite-fille, la fille de Kate", pourFamille: "la petite-fille de Robert", desc: "Elle a 19 ans. Elle est étudiante. Elle vous appelle le mercredi soir.", descFamille: "Elle a 19 ans. Elle est étudiante. Elle appelle Robert le mercredi soir." },
    camille: { nom: "Camille", pourAine: "votre belle-fille, la femme d'Antoine", pourFamille: "la belle-fille de Robert", desc: "Elle a 50 ans. Elle est infirmière. Elle passe le jeudi soir." },
    pierre:  { nom: "Pierre",  pourAine: "votre frère", pourFamille: "le frère de Robert", desc: "Il a 81 ans. Il habite à Villeurbanne. Vous jouez à la belote ensemble le mardi.", descFamille: "Il a 81 ans. Il habite à Villeurbanne. Il joue à la belote avec Robert le mardi." },
    massi:   { nom: "Massi",   pourAine: "votre voisin du 2e étage", pourFamille: "le voisin de Robert", desc: "Il a 61 ans. Il passe prendre le café le samedi après-midi." },
    terence: { nom: "Terence", pourAine: "du CCAS de la mairie", pourFamille: "agent du CCAS de Lyon 3e", desc: "Il organise les sorties des aînés du quartier. Il connaît le thé dansant." },
    jeanne:  { nom: "Jeanne",  pourAine: "", pourFamille: "la mère de Camille", desc: "Elle a 79 ans. Elle habite à Villeurbanne." }
  };

  /* ---------- Fiche « Qui est-ce ? » ---------- */
  var feuille;
  function ouvrirFiche(cle, declencheur) {
    var p = CERCLE[cle];
    if (!p) return;
    var senior = html.dataset.cible !== "famille";
    var lien = senior ? p.pourAine : p.pourFamille;
    var desc = senior ? p.desc : (p.descFamille || p.desc);
    if (!feuille) {
      feuille = document.createElement("dialog");
      feuille.className = "s-feuille";
      feuille.setAttribute("aria-labelledby", "fiche-nom");
      feuille.tabIndex = -1;
      document.body.appendChild(feuille);
      feuille.addEventListener("click", function (e) { if (e.target === feuille) feuille.close(); });
    }
    var appeler = cle === "robert" && !senior ? "Appeler Robert" : "Appeler " + p.nom;
    feuille.innerHTML =
      '<div class="s-feuille__poignee" aria-hidden="true"></div>' +
      '<p class="t-surtitre">Qui est-ce ?</p>' +
      '<div class="s-fiche__entete">' +
        '<img class="s-avatar s-avatar--xl" src="' + base + 'img/portraits/' + cle + '.jpg" alt="Photo de ' + p.nom + '">' +
        '<div class="pile-2"><h2 class="s-fiche__nom" id="fiche-nom">' + p.nom + '</h2>' +
        (lien ? '<p class="s-fiche__lien">' + lien + '</p>' : '') + '</div>' +
      '</div>' +
      '<p class="t-corps">' + desc + '</p>' +
      '<button type="button" class="s-ecouter" data-ecouter="#fiche-texte" aria-pressed="false"><span class="s-ecouter__rond">' + icone("lecture") + '</span>Écouter</button>' +
      '<span id="fiche-texte" hidden>' + p.nom + ", " + lien + ". " + desc + '</span>' +
      '<div class="pile">' +
        '<a class="s-btn s-btn--principal s-btn--plein" href="tel:">' + icone("telephone") + appeler + '</a>' +
        '<button type="button" class="s-btn s-btn--secondaire s-btn--plein" data-fermer>' + icone("croix") + 'Fermer</button>' +
      '</div>';
    feuille.querySelector("[data-fermer]").addEventListener("click", function () { feuille.close(); });
    feuille.onclose = function () { if (declencheur) declencheur.focus(); };
    if (!feuille.open) feuille.showModal();
    feuille.focus(); // le focus va sur la feuille ; le lecteur d'écran lit le titre (aria-labelledby)
  }

  document.addEventListener("click", function (e) {
    var p = e.target.closest("[data-personne]");
    if (p) { e.preventDefault(); ouvrirFiche(p.dataset.personne, p); return; }

    var ec = e.target.closest("[data-ecouter]");
    if (ec) { e.preventDefault(); ecouter(ec); return; }

    // Cercle, au centre de la barre : le symbole fait un tour, puis on change d'écran.
    // Sans animation si le téléphone demande de les réduire.
    var centre = e.target.closest(".s-nav__item--centre");
    if (centre && !e.metaKey && !e.ctrlKey) {
      var calme = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
      if (!calme) {
        e.preventDefault();
        centre.classList.remove("est-touche");
        void centre.offsetWidth; // relance l'animation à chaque toucher
        centre.classList.add("est-touche");
        setTimeout(function () { window.location.href = centre.href; }, 450);
      }
      return;
    }

    var ch = e.target.closest("[data-choix] > button");
    if (ch) {
      ch.parentElement.querySelectorAll("button").forEach(function (b) { b.setAttribute("aria-pressed", b === ch ? "true" : "false"); });
      return;
    }

    var eq = e.target.closest("[data-equite]");
    if (eq) { choisirAidant(eq.dataset.equite); }
  });

  /* ---------- Écouter ---------- */
  function ecouter(bouton) {
    if (!("speechSynthesis" in window)) return;
    if (speechSynthesis.speaking) { speechSynthesis.cancel(); bouton.setAttribute("aria-pressed", "false"); return; }
    var cible = document.querySelector(bouton.dataset.ecouter || "main") || document.querySelector("main");
    var texte = (cible.innerText || cible.textContent).replace(/\s+/g, " ").trim();
    var u = new SpeechSynthesisUtterance(texte);
    u.lang = "fr-FR"; u.rate = 0.9;
    u.onend = function () { bouton.setAttribute("aria-pressed", "false"); };
    bouton.setAttribute("aria-pressed", "true");
    speechSynthesis.speak(u);
  }

  /* ---------- Équité ---------- */
  var EQUITE = [
    { k: "antoine", nom: "Antoine", h: 14, e: 180, c: 1 },
    { k: "kate",    nom: "Kate",    h: 4,  e: 140, c: 2 },
    { k: "maxime",  nom: "Maxime",  h: 6,  e: 25,  c: 3 },
    { k: "alyah",   nom: "Alyah",   h: 5,  e: 20,  c: 4 },
    { k: "camille", nom: "Camille", h: 7,  e: 60,  c: 5 },
    { k: "pierre",  nom: "Pierre",  h: 6,  e: 0,   c: 6 },
    { k: "massi",   nom: "Massi",   h: 8,  e: 0,   c: 7 }
  ];
  function somme(cle) { return EQUITE.reduce(function (t, m) { return t + m[cle]; }, 0); }
  function top(cle, unite) {
    return EQUITE.slice().sort(function (a, b) { return b[cle] - a[cle]; }).filter(function (m) { return m[cle] > 0; })
      .slice(0, 3).map(function (m) { return m.nom + " " + m[cle] + unite; }).join(", ");
  }
  function choisirAidant(cle) {
    var bloc = document.querySelector("[data-jauges]");
    if (!bloc) return;
    var cur = EQUITE.filter(function (m) { return m.k === cle; })[0];
    document.querySelectorAll("[data-equite]").forEach(function (b) { b.setAttribute("aria-pressed", b.dataset.equite === cle ? "true" : "false"); });
    var H = somme("h"), E = somme("e");
    [["h", " h", H], ["e", " €", E]].forEach(function (j) {
      var k = j[0], u = j[1], tot = j[2];
      var g = bloc.querySelector('[data-jauge="' + k + '"]');
      g.querySelectorAll(".s-jauge__part").forEach(function (part) {
        if (!cur || part.dataset.aidant === cle) part.removeAttribute("data-eteinte"); else part.setAttribute("data-eteinte", "");
      });
      var val = bloc.querySelector('[data-valeur="' + k + '"]'), sous = bloc.querySelector('[data-sous="' + k + '"]');
      if (!cur) {
        val.textContent = tot + u;
        sous.textContent = (k === "h" ? "Les plus présents : " : "Les plus gros montants : ") + top(k, u) + ".";
      } else {
        val.textContent = cur.nom + " : " + cur[k] + u;
        sous.textContent = cur[k] > 0
          ? Math.round(cur[k] / tot * 100) + (k === "h" ? " % du temps du cercle, sur " : " % des dépenses, sur ") + tot + u + "."
          : cur.nom + " donne du temps, pas d'argent.";
      }
    });
  }

  /* Fiche ouverte à l'arrivée (galerie) */
  document.addEventListener("DOMContentLoaded", function () {
    if (q.get("fiche")) ouvrirFiche(q.get("fiche"));
    if (q.get("aidant")) choisirAidant(q.get("aidant"));
  });

  // Un fil de discussion s'ouvre en bas, sur le dernier message. ?defiler=<id> montre un passage.
  window.addEventListener("load", function () {
    var fil = document.querySelector("[data-fil]");
    if (!fil) return;
    var cible = q.get("defiler") && document.getElementById(q.get("defiler"));
    if (cible) fil.scrollTop = cible.offsetTop - fil.offsetTop - 60;
    else fil.scrollTop = fil.scrollHeight;
  });

  // Saisie du fil : Dicter tant que le champ est vide, puis Envoyer. ?texte=... pré-remplit (galerie).
  document.addEventListener("DOMContentLoaded", function () {
    document.querySelectorAll(".s-saisie").forEach(function (f) {
      var champ = f.querySelector("input");
      if (!champ) return;
      var maj = function () { f.classList.toggle("a-du-texte", champ.value.trim() !== ""); };
      champ.addEventListener("input", maj);
      if (q.get("texte")) champ.value = q.get("texte");
      maj();
    });
  });
  // Interrupteurs des réglages : l'état s'écrit aussi en toutes lettres.
  document.addEventListener("click", function (e) {
    var b = e.target.closest('[role="switch"]');
    if (!b) return;
    var on = b.getAttribute("aria-checked") !== "true";
    b.setAttribute("aria-checked", on ? "true" : "false");
    var t = b.querySelector("[data-etat]"); if (t) t.textContent = on ? "Oui" : "Non";
  });
})();
