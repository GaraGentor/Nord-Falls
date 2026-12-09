/**
 * TO THE NORTH – Feedback-Formular automatisch erstellen
 * ======================================================
 * 1. https://script.google.com -> "Neues Projekt"
 * 2. Den gesamten Inhalt dieser Datei einfügen (vorhandenen Code ersetzen), speichern.
 * 3. Oben im Dropdown die Funktion wählen -> "Ausführen":
 *      erstelleHauptformular = 16 Fragen, ca. 5 Min. (für alle Tester)
 *      erstelleFormular      = Langversion, ca. 120 Fragen (Fundus für gezielte Mini-Umfragen)
 * 4. Berechtigung erlauben (Google warnt bei eigenen Skripten: "Erweitert" -> "Weiter zu ...").
 * 5. Im Ausführungsprotokoll stehen die Links zum fertigen Google-Formular.
 * 6. In Tally: "Create form" -> "Import" -> "Google Forms" -> Link einfügen.
 */

let F; // aktuelles Formular

// ---------- Helfer ----------
function sec_(title, desc) { const p = F.addPageBreakItem().setTitle(title); if (desc) p.setHelpText(desc); }
function scale_(t, lo, hi) { F.addScaleItem().setTitle(t).setBounds(1, 5).setLabels(lo || 'sehr schlecht', hi || 'sehr gut'); }
function agree_(t) { scale_(t, 'stimme gar nicht zu', 'stimme voll zu'); }
function choice_(t, opts) { F.addMultipleChoiceItem().setTitle(t).setChoiceValues(opts); }
function multi_(t, opts) { F.addCheckboxItem().setTitle(t).setChoiceValues(opts); }
function yesno_(t) { choice_(t, ['Ja', 'Nein']); }
function text_(t, help) { const i = F.addParagraphTextItem().setTitle(t); if (help) i.setHelpText(help); }
function grid_(t, rows, cols) { F.addGridItem().setTitle(t).setRows(rows).setColumns(cols); }

function neuesFormular_(titel, beschreibung) {
  F = FormApp.create(titel);
  F.setDescription(beschreibung);
  F.setProgressBar(true);
  F.setCollectEmail(false);
}

function logLinks_() {
  Logger.log('Bearbeiten: ' + F.getEditUrl());
  Logger.log('Ausfüllen (für Tally-Import): ' + F.getPublishedUrl());
}

// ---------- Hauptformular (16 Fragen, ca. 5 Minuten) ----------
function erstelleHauptformular() {
  neuesFormular_('To The North – Feedback',
    'Danke fürs Testen! 16 kurze Fragen, ca. 5 Minuten. Alles ist freiwillig. ' +
    'Skala: 1 = sehr schlecht / stimme gar nicht zu, 5 = sehr gut / stimme voll zu.');

  // Einordnung
  choice_('Wie weit bist du gekommen?', ['Tutorial', '1. Biom', '2. Biom', 'später', 'Endboss erreicht', 'Endboss besiegt']);
  choice_('Kennst du Roguelikes / Roguelites (Run-basierte Spiele)?', ['ja, spiele ich oft', 'ein paar', 'nein']);

  // Eindruck & Verständnis
  scale_('Wie gut hat dir das Spiel insgesamt gefallen?');
  multi_('Was war dir NACH dem Tutorial noch unklar?', [
    'Kampf / Zugrad / Aktionspunkte', 'Elemente & Element-Effekte', 'Fähigkeiten einverleiben / ersetzen',
    'Monster fangen', 'Beute in die Tasche ziehen', 'Karte / Pfade / Biome', 'Eier & Ei-Attacken',
    'Kerkermeister / permanente Upgrades', 'Relikte / Items', 'Was nach einem verlorenen Run bleibt', 'Nichts, alles klar']);
  agree_('Die Kämpfe machen Spaß.');
  agree_('Ich verstehe Elemente und Synergien.');
  multi_('Welche dieser Dinge hast du NICHT gefunden oder nie benutzt?', [
    'Element-Leihgabe (Kugel auf Partner ziehen)', 'Gegner-Attacken im Kampf ansehen', 'Fähigkeiten einverleiben',
    'Ei-Attacken', 'Element-Effekte von Kombinationen', 'Inventar / Items', 'Auto / Kampf-Geschwindigkeit',
    'Team sortieren / austauschen', 'Hab alles gefunden']);

  // Balance & Motivation
  choice_('Wie schwer ist das Spiel?', ['viel zu leicht', 'leicht', 'genau richtig', 'schwer', 'viel zu schwer']);
  agree_('Auch nach einem verlorenen Run habe ich das Gefühl, voranzukommen.');
  multi_('Falls du aufgehört hast: Warum?', [
    'keine Zeit', 'zu schwer', 'zu leicht', 'langweilig geworden', 'zu unübersichtlich', 'Bug', 'Akku / Performance', 'anderes']);

  // Gesamturteil
  F.addScaleItem().setTitle('Wie wahrscheinlich ist es, dass du das Spiel einem Freund empfiehlst?')
    .setBounds(0, 10).setLabels('gar nicht', 'auf jeden Fall');
  choice_('Würdest du das Spiel auf Steam kaufen?', [
    'ja, zum normalen Preis', 'ja, aber eher im Sale', 'vielleicht', 'nein']);

  // Freitext
  text_('Was ist das BESTE am Spiel?');
  text_('Was nervt dich am MEISTEN?');
  text_('Bugs oder Abstürze?', 'Optional: Was hast du gemacht, was ist passiert, wo im Spiel?');
  text_('Sonst noch was?', 'Optional: Wünsche, Ideen, Lob, Kritik.');

  logLinks_();
}

// ---------- Langversion ----------
function erstelleFormular() {
  neuesFormular_('To The North – Feedback',
    'Danke, dass du To The North getestet hast! Das Formular dauert etwa 10-15 Minuten. ' +
    'Alle Fragen sind freiwillig. Überspring einfach alles, was du im Spiel nicht gesehen hast. ' +
    'Skala: 1 = sehr schlecht / stimme gar nicht zu, 5 = sehr gut / stimme voll zu.');

  // 0
  F.addSectionHeaderItem().setTitle('Über dich');
  choice_('Wie oft spielst du Videospiele?', ['täglich', 'wöchentlich', 'selten', 'fast nie']);
  choice_('Kennst du Roguelikes / Roguelites (z. B. Deckbuilder, Run-basierte Spiele)?', ['ja, spiele ich oft', 'ein paar', 'nein']);
  choice_('Kennst du Monster-Sammel-Spiele?', ['ja, oft', 'ein bisschen', 'nein']);
  choice_('Auf welchem Gerät hast du gespielt?', ['Handy (Android)', 'Tablet', 'PC']);
  choice_('Wie lange hast du ungefähr gespielt?', ['< 30 Min', '30-60 Min', '1-3 Std', '> 3 Std']);
  choice_('Wie viele Runs hast du gestartet?', ['1', '2-5', '6-15', 'mehr']);
  choice_('Wie weit bist du maximal gekommen?', ['Tutorial', '1. Biom', '2. Biom', 'später', 'Endboss erreicht', 'Endboss besiegt']);
  choice_('In welcher Sprache hast du gespielt?', ['Deutsch', 'Englisch']);

  // 1
  sec_('Erster Eindruck');
  scale_('Wie gut hat dir das Spiel insgesamt gefallen?');
  agree_('Mir war schnell klar, worum es im Spiel geht.');
  agree_('Das Spiel hat mich in den ersten 5 Minuten gepackt.');
  text_('Beschreibe das Spiel in einem Satz, so wie du es einem Freund erklären würdest.');
  text_('Was war dein erster Gedanke beim Startbildschirm / Intro?');

  // 2
  sec_('Tutorial & Einstieg');
  choice_('Hast du das Tutorial gespielt?', ['ganz', 'teilweise, dann übersprungen', 'gar nicht']);
  scale_('Wie verständlich waren die Erklärungen?');
  choice_('Länge des Tutorials', ['zu kurz', 'genau richtig', 'zu lang']);
  choice_('Tempo des Tutorials', ['zu langsam', 'passt', 'zu schnell']);
  multi_('Welche Dinge waren dir NACH dem Tutorial noch unklar?', [
    'Kampfablauf / Zugrad / Aktionspunkte', 'Elemente & Element-Effekte', 'Element-Leihgabe (Kugel auf Partner ziehen)',
    'Fähigkeiten einverleiben / ersetzen', 'Monster fangen', 'Beute in die Tasche ziehen', 'Karte / Pfade / Biome',
    'Eier & Ei-Attacken', 'Kerkermeister / permanente Upgrades', 'Relikte / Boss-Relikte', 'Items / Inventar / Tränke',
    'Was nach einem verlorenen Run bleibt', 'Nichts, alles klar']);
  text_('Gab es einen Moment, an dem du nicht wusstest, was du tun sollst? Wo?');
  choice_('Hast du die Tipps (Ladebildschirm / Tipp-Fenster) gelesen?', ['immer', 'manchmal', 'nie']);
  scale_('Wie hilfreich waren die Tipps?');
  yesno_('Wusstest du, dass vieles per Drag & Drop / Wischen geht?');
  text_('Hast du etwas erst sehr spät (oder durch Zufall) entdeckt? Was?');

  // 3
  sec_('Kampfsystem');
  scale_('Wie viel Spaß machen die Kämpfe?');
  agree_('Ich verstehe, warum ich einen Kampf gewonnen / verloren habe.');
  agree_('Das Zugrad (Reihenfolge, Aktionspunkte) ist verständlich.');
  agree_('Ich kann gut einschätzen, wie viel Schaden eine Attacke macht.');
  choice_('Hast du dir die Attacken der Gegner angeschaut?', ['oft', 'manchmal', 'nie', 'wusste nicht, dass das geht']);
  agree_('Statuseffekte (Gift, Schilde usw.) sind verständlich.');
  choice_('Kampfdauer', ['zu kurz', 'passt', 'zu lang']);
  multi_('Hast du "Auto" oder die Geschwindigkeits-Einstellung benutzt?', ['Auto', 'Geschwindigkeit', 'keins davon', 'kannte ich nicht']);
  scale_('Fühlen sich deine Entscheidungen im Kampf taktisch an?', 'nur draufhauen', 'sehr taktisch');
  text_('Welcher Gegner / Kampf war unfair oder frustrierend? Warum?');

  // 4
  sec_('Fähigkeiten (Skills)');
  scale_('Wie interessant findest du die Fähigkeiten insgesamt?');
  agree_('Es gibt genug Abwechslung bei den Fähigkeiten.');
  agree_('Die Beschreibungen der Fähigkeiten sind verständlich.');
  choice_('Hast du Fähigkeiten von Monstern einverleibt?', ['oft', 'selten', 'nie', 'wusste nicht wie']);
  agree_('Das Auswählen / Ersetzen einer Fähigkeit nach dem Kampf ist klar.');
  text_('Welche Fähigkeit fandest du zu stark?');
  text_('Welche Fähigkeit fandest du nutzlos / hast du nie genommen?');
  choice_('Hast du Ei-Attacken freigeschaltet und benutzt?', ['ja', 'nein', 'wusste nicht, dass es die gibt']);
  text_('Deine Lieblingsfähigkeit und warum?');

  // 5
  sec_('Elemente & Synergien');
  agree_('Ich verstehe das Element-System.');
  choice_('Hast du dir die Element-Effekte von Kombinationen angeschaut?', ['oft', 'manchmal', 'nie', 'wusste nicht, dass es das gibt']);
  choice_('Hast du dein Team bewusst nach Element-Kombinationen zusammengestellt?', ['ja, gezielt', 'ein bisschen', 'nein']);
  choice_('Hast du die Element-Leihgabe benutzt?', ['oft', 'selten', 'nie', 'wusste nicht wie']);
  agree_('Synergien (Elemente + Fähigkeiten + Relikte) fühlen sich belohnend an.');
  text_('Gab es eine Kombination, die sich "kaputt stark" angefühlt hat? Welche?');
  text_('Gab es eine Kombination, die du erwartet hast, die aber nicht funktioniert hat?');
  choice_('Hast du vor Biomen geplant, welche Elemente du brauchst (Pfad-Elemente)?', ['ja', 'manchmal', 'nein', 'wusste nicht, dass das wichtig ist']);
  scale_('Wie übersichtlich sind Element-Symbole und -Farben?');

  // 6
  sec_('Monster, Team & Sammeln');
  scale_('Wie gefallen dir die Monster optisch?');
  agree_('Die Monster fühlen sich unterschiedlich genug an.');
  scale_('Wie viel Spaß macht das Fangen / Sammeln?');
  choice_('Hast du dein Team während eines Runs oft ausgetauscht?', ['oft', 'manchmal', 'nie']);
  multi_('Falls selten oder nie: Warum?', ['wollte Fortschritt nicht verlieren', 'wusste nicht wie', 'neue Monster waren schwächer', 'kein Grund dazu']);
  agree_('Die Sammlung (alle entdeckten Arten) motiviert mich.');
  agree_('Seltene Monster fühlen sich spürbar besonders an.');
  agree_('Das Ei-System (Eier freischalten / Ei-Konfigurator) ist verständlich.');
  text_('Dein Lieblingsmonster?');

  // 7
  sec_('Karte, Pfade & Ereignisse');
  agree_('Ich weiß, was mich auf einem Feld erwartet.');
  agree_('Pfad-Entscheidungen fühlen sich wichtig an.');
  grid_('Wie gut gefallen dir diese Felder / Ereignisse?',
    ['Trainer-Kämpfe', 'Laden / Shop', 'Lager / Heil-Camp', 'Schatzkiste', 'Glücksrad', 'Leere / Void-Ereignis',
     'Konfrontation', 'Urteil', 'Edelsteine', 'Trank-, Relikt- & Fähigkeits-Belohnungen', 'Weltenfresser'],
    ['1', '2', '3', '4', '5', 'nicht gesehen']);
  text_('Welches Ereignis war unklar oder langweilig?');
  text_('Welche Art Ereignis würdest du dir zusätzlich wünschen?');
  agree_('Die Biome unterscheiden sich genug (Optik, Gegner, Gefühl).');

  // 8
  sec_('Items, Relikte & Beute');
  agree_('Items und Tränke sind verständlich.');
  choice_('Hast du dein Inventar regelmäßig benutzt?', ['oft', 'manchmal', 'vergessen', 'wusste nicht wo']);
  scale_('Wie interessant sind die Relikte?');
  agree_('Boss-Relikte fühlen sich besonders / stark genug an.');
  agree_('Das Beute-System (in die Tasche ziehen) ist verständlich.');
  yesno_('Hast du schon mal Beute aus Versehen liegen gelassen?');
  text_('Welches Item / Relikt war zu stark oder zu schwach?');

  // 9
  sec_('Fortschritt zwischen den Runs');
  agree_('Auch nach einem verlorenen Run habe ich das Gefühl, voranzukommen.');
  agree_('Mir ist klar, was ich beim Kerkermeister / im Hub-Camp verbessern kann.');
  agree_('Die permanenten Upgrades lohnen sich spürbar.');
  agree_('Mir ist klar, was Boss-Tränen sind und wofür man sie braucht.');
  agree_('Nach einem Run wollte ich direkt einen neuen starten.');
  multi_('Was hat dich motiviert weiterzuspielen?', ['neue Monster', 'Upgrades', 'Endboss schaffen', 'Synergien ausprobieren', 'Story', 'Highscore / weiter kommen', 'nichts davon']);
  multi_('Falls du aufgehört hast: Warum?', ['keine Zeit', 'zu schwer', 'zu leicht', 'langweilig geworden', 'zu unübersichtlich', 'Bug', 'Akku / Performance', 'anderes']);

  // 10
  sec_('Schwierigkeit & Balance');
  choice_('Gesamtschwierigkeit', ['viel zu leicht', 'leicht', 'genau richtig', 'schwer', 'viel zu schwer']);
  text_('Wo war der größte Schwierigkeits-Sprung?');
  choice_('Schwierigkeit der Bosse', ['zu leicht', 'passt', 'zu schwer', 'nicht erreicht']);
  scale_('Glück oder Können: Was entscheidet mehr?', 'alles Glück', 'alles Können');
  text_('Gab es eine Strategie, die immer funktioniert hat?');

  // 11
  sec_('Story, Endboss & Atmosphäre', 'Endboss-Fragen einfach überspringen, falls du ihn nicht erreicht hast.');
  scale_('Wie gefällt dir die Story / das Intro?');
  yesno_('Hast du den Endboss erreicht?');
  scale_('Wie fandest du den Endkampf (Intro, Gefühl, Fairness)?');
  scale_('Wie fandest du das Ende / Outro?');
  scale_('Wie gefällt dir die Musik?');
  scale_('Wie gefallen dir die Soundeffekte?');
  scale_('Wie gefällt dir der Grafikstil insgesamt?');

  // 12
  sec_('Bedienung, UI & Technik');
  scale_('Wie gut lässt sich das Spiel bedienen (Touch / Maus)?');
  agree_('Texte sind gut lesbar (Größe, Kontrast).');
  agree_('Ich finde mich in den Menüs zurecht.');
  agree_('Buttons sind groß genug und gut zu treffen.');
  text_('Gab es Stellen, an denen du dachtest "darauf kann man klicken" und es ging nicht (oder umgekehrt)?');
  choice_('Ladezeiten', ['kein Problem', 'manchmal störend', 'zu lang']);
  yesno_('Waren Ruckeln, Hitze oder Akku-Verbrauch auffällig?');
  text_('Bugs oder Abstürze?', 'Was hast du gemacht, was ist passiert, wo im Spiel? Auch Ruckeln/Hitze hier beschreiben.');
  yesno_('Gab es Übersetzungsfehler, fehlende oder komische Texte?');
  text_('Falls ja: Welche Texte?');

  // 13
  sec_('Abschluss');
  F.addScaleItem().setTitle('Wie wahrscheinlich ist es, dass du das Spiel einem Freund empfiehlst?')
    .setBounds(0, 10).setLabels('gar nicht', 'auf jeden Fall');
  choice_('Würdest du das Spiel weiterspielen, wenn es fertig ist?', ['ja', 'vielleicht', 'nein']);
  choice_('Würdest du dafür Geld ausgeben?', ['nein', 'bis 2 €', '2-5 €', '5-10 €', 'mehr']);
  text_('Was ist das BESTE am Spiel?');
  text_('Was ist das NERVIGSTE am Spiel?');
  text_('Wenn du EINE Sache ändern könntest, welche?');
  text_('An welches andere Spiel hat es dich erinnert?');
  F.addTextItem().setTitle('Darf ich dich für Rückfragen kontaktieren? Dann hinterlass hier einen Kontakt (optional).');

  logLinks_();
}
