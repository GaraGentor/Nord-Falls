/**
 * TO THE NORTH – Feedback form (ENGLISH)
 * ======================================
 * Use a NEW Apps Script project (or replace all code in the old one), otherwise names clash.
 * Run "createFeedbackForm" -> links appear in the execution log.
 */

let F;

function createFeedbackForm() {
  F = FormApp.create('To The North – Feedback');
  F.setDescription(
    'Thanks for playing To The North! 16 quick questions, about 5 minutes. Everything is optional and anonymous. ' +
    'Scale: 1 = very bad / strongly disagree, 5 = very good / strongly agree.');
  F.setProgressBar(true);
  F.setCollectEmail(false);
  F.setLimitOneResponsePerUser(false);   // no Google login needed
  F.setPublishingSummary(false);         // respondents can't see other answers
  F.setConfirmationMessage('Thank you so much! Your feedback really helps me make the game better.');

  // About you
  F.addSectionHeaderItem().setTitle('About you');
  choice_('How far did you get?', ['Tutorial', '1st biome', '2nd biome', 'further', 'Reached the final boss', 'Beat the final boss']);
  choice_('Do you know roguelikes / roguelites (run-based games)?', ['yes, I play them a lot', 'a few', 'no']);

  // Impression & understanding
  sec_('Impression & understanding');
  scale_('How much did you enjoy the game overall?');
  multi_('What was still unclear to you AFTER the tutorial?', [
    'Combat / turn wheel / action points', 'Elements & element effects', 'Absorbing / replacing skills',
    'Catching monsters', 'Dragging loot into the bag', 'Map / paths / biomes', 'Eggs & egg attacks',
    'Jailer / permanent upgrades', 'Relics / items', 'What you keep after losing a run', 'Nothing, all clear']);
  agree_('The battles are fun.');
  agree_('I understand elements and synergies.');
  multi_('Which of these did you NOT find or never use?', [
    'Element loan (dragging the orb onto a partner)', 'Checking enemy attacks in battle', 'Absorbing skills',
    'Egg attacks', 'Element effects of combinations', 'Inventory / items', 'Auto / battle speed',
    'Sorting / swapping the team', 'Found everything']);

  // Balance & motivation
  sec_('Balance & motivation');
  choice_('How difficult is the game?', ['way too easy', 'easy', 'just right', 'hard', 'way too hard']);
  agree_('Even after losing a run, I feel like I am making progress.');
  multi_('If you stopped playing: why?', [
    'no time', 'too hard', 'too easy', 'got boring', 'too confusing', 'bug', 'battery / performance', 'other']);

  // Verdict
  sec_('Your verdict');
  F.addScaleItem().setTitle('How likely are you to recommend the game to a friend?')
    .setBounds(0, 10).setLabels('not at all', 'definitely');
  choice_('Would you buy the game on Steam?', ['yes, at full price', 'yes, but rather on sale', 'maybe', 'no']);
  text_('What is the BEST thing about the game?');
  text_('What annoys you the MOST?');
  text_('Any bugs or crashes?', 'Optional: What did you do, what happened, where in the game?');
  text_('Anything else?', 'Optional: wishes, ideas, praise, criticism.');

  Logger.log('Edit / see responses: ' + F.getEditUrl());
  Logger.log('Share this link with players: ' + F.getPublishedUrl());
}

// ---------- helpers (the trailing _ hides them from the Run dropdown) ----------
function sec_(title, desc) { const p = F.addPageBreakItem().setTitle(title); if (desc) p.setHelpText(desc); }
function scale_(t, lo, hi) { F.addScaleItem().setTitle(t).setBounds(1, 5).setLabels(lo || 'very bad', hi || 'very good'); }
function agree_(t) { scale_(t, 'strongly disagree', 'strongly agree'); }
function choice_(t, opts) { F.addMultipleChoiceItem().setTitle(t).setChoiceValues(opts); }
function multi_(t, opts) { F.addCheckboxItem().setTitle(t).setChoiceValues(opts); }
function text_(t, help) { const i = F.addParagraphTextItem().setTitle(t); if (help) i.setHelpText(help); }
