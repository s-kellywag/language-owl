#!/usr/bin/env python3
"""Writes the sample courses in sample-course/ from the content below. Re-run after editing; never hand-edit the JSON.

    python3 tools/build_sample_course.py            write sample-course/spanish-a2 and sample-course/french-a1
    python3 tools/build_sample_course.py --check    exit 1 if the files on disk differ from what this script writes

All lesson content here was written from scratch for this repository (CC BY 4.0, see sample-course/LICENSE).
The learner is fictional; every name in a dialogue is invented. Timestamps use a fixed -05:00 offset (the
course's time zone in December), so the output is byte-for-byte reproducible.
"""
import json
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent / "sample-course"
TZ = "-05:00"


# ---------------------------------------------------------------- builders

def card(cid, front, back, target, track, hints=None, direction="to-target", purpose="current-module", **extra):
    c = {"id": cid, "front": front, "back": back, "direction": direction, "purpose": purpose,
         "track": track, "target": target, "speak": True}
    if hints:
        c["hints"] = hints
    c.update(extra)
    return c


def choose(iid, stem, options, answer, track, explanation, target=None):
    return {"id": iid, "stem": stem, "options": options, "answer": answer, "track": track,
            "target": target or answer.lower(), "explanation": explanation}


def rewrite(iid, source, trigger, accept, target, track, explanation):
    return {"id": iid, "source": source, "trigger": trigger, "accept": accept, "target": target,
            "track": track, "explanation": explanation}


def line(iid, speaker, stem, track, lemma=None, accept=None, target=None, explanation=None):
    i = {"id": iid, "speaker": speaker, "stem": stem, "track": track}
    if lemma:
        i["lemma"] = lemma
    if accept:
        i.update({"accept": accept, "target": target, "explanation": explanation})
    return i


def session(course, date, module, note, points, detail, cards, activities, journal, minutes, first_day=False):
    """minutes: (flashcards, each activity, journal)."""
    fc, am, jm = minutes
    blocks = [{"type": "flashcards", "minutes": fc, "refs": [c["id"] for c in cards]}]
    blocks += [{"type": "activity", "minutes": am, "refs": [a["id"]]} for a in activities]
    blocks.append({"type": "journal", "minutes": jm, "refs": [j["id"] for j in journal]})
    s = {"schemaVersion": 2, "kind": "session", "courseId": course, "date": date,
         "generated": f"{prev_day(date)}T03:30:00{TZ}", "generatedBy": "sample-generator",
         "reviewStatus": "unchecked", "moduleId": module, "grammarNote": note}
    if points:
        s["grammarPoints"] = points
    if detail:
        s["grammarDetail"] = detail
    s.update({"targetMinutes": sum(b["minutes"] for b in blocks), "blocks": blocks,
              "flashcards": cards, "activities": activities, "journal": journal})
    if first_day:
        s["_firstDay"] = "true"
    return s


def prev_day(date):
    y, m, d = map(int, date.split("-"))
    return f"{y:04d}-{m:02d}-{d - 1:02d}" if d > 1 else f"{y:04d}-{m - 1:02d}-30"


def stamp(date, hh, mm):
    return f"{date}T{hh:02d}:{mm:02d}:00{TZ}"


# ---------------------------------------------------------------- Spanish A2

ES = "spanish-a2"
ES_COURSE = {
    "schemaVersion": 2, "kind": "course", "id": ES, "title": "Spanish A2: everyday and work",
    "level": "A2", "targetLanguage": "es-MX", "learnerLanguage": "en-US", "ttsVoice": "es-MX",
    "timeZone": "America/New_York", "dailyMinutes": 30, "primaryTrack": "work",
    "tracks": [
        {"id": "work", "label": "Work and meetings"},
        {"id": "travel", "label": "Travel"},
        {"id": "food", "label": "Food and markets"},
        {"id": "neighbors", "label": "Neighbors and small talk"},
    ],
    "modules": [
        {"id": "preterite", "title": "Finished past: the preterite",
         "grammarFocus": ["Regular preterite endings", "Common irregular stems: ir, hacer, tener, estar, poder"],
         "vocabularyThemes": ["the weekend", "office tasks", "trips"]},
        {"id": "imperfect", "title": "Background past: the imperfect",
         "grammarFocus": ["Imperfect endings", "Imperfect for habits and background, preterite for events"],
         "vocabularyThemes": ["childhood", "the neighborhood", "how a company started"]},
        {"id": "future", "title": "Plans: ir a + infinitive and the simple future",
         "grammarFocus": ["ir a + infinitive", "Simple future endings and irregular stems"],
         "vocabularyThemes": ["the week ahead", "travel plans", "follow-ups at work"]},
        {"id": "advice", "title": "Advice: deber, tener que and friendly commands",
         "grammarFocus": ["deber and tener que + infinitive", "Affirmative tú commands"],
         "vocabularyThemes": ["tips for a new job", "health", "asking for help"]},
    ],
    "ui": {"today": "Hoy", "cards": "Tarjetas", "activities": "Actividades", "journal": "Diario", "progress": "Progreso",
           "greetingMorning": "Buenos días", "greetingAfternoon": "Buenas tardes", "greetingEvening": "Buenas noches",
           "voiceSample": "Hola, ¿qué tal?", "finished": "¡Listo!"},
    "license": "CC BY 4.0",
}

AFTER_CLASS = "after-class"


def es_after_class(day):
    return {"id": f"jrn-es-d{day}-class", "when": AFTER_CLASS,
            "prompt": "¿Qué practicaste hoy en tu clase? Escribe dos o tres frases.",
            "promptGloss": "What did you practice in your class today? Write two or three sentences.",
            "suggestedLength": "2 to 3 sentences"}


ES_SESSIONS = [
    session(ES, "2026-12-01", "preterite",
            "Use the preterite for actions that finished at a clear point, like ayer or el lunes. "
            "Regular -ar verbs end in -é for yo and -ó for él or ella.",
            [{"label": "-ar verbs: -é, -aste, -ó", "example": "trabajar: trabajo, trabajé"},
             {"label": "-er and -ir verbs: -í, -iste, -ió", "example": "vivir: vivo, viví"}],
            "Regular preterite endings. -ar: -é, -aste, -ó, -amos, -aron. -er and -ir: -í, -iste, -ió, -imos, -ieron. "
            "Spelling changes keep the sound: llegar becomes llegué, empezar becomes empecé. "
            "Ir and ser share one irregular set: fui, fuiste, fue, fuimos, fueron.",
            [card("card-es-pret-llame", "I called the client yesterday.", "Llamé al cliente ayer.", "llamé", "work",
                  ["preterite, yo form", "the verb is llamar"], chain=["llamar", "llamé"]),
             card("card-es-pret-terminaste", "Did you finish the report?", "¿Terminaste el informe?", "terminaste", "work",
                  ["tú form, a finished action", "the verb is terminar"]),
             card("card-es-pret-compro", "She bought bread at the market.", "Compró pan en el mercado.", "compró", "food",
                  ["él or ella form", "the verb is comprar"]),
             card("card-es-pret-fui", "I went to the airport by taxi.", "Fui al aeropuerto en taxi.", "fui", "travel",
                  ["ir is irregular in the preterite", "it is the same form as ser"]),
             card("card-es-pret-comimos", "We ate with the neighbors on Sunday.", "Comimos con los vecinos el domingo.",
                  "comimos", "neighbors", ["nosotros form of an -er verb", "the verb is comer"]),
             card("card-es-anoche", "anoche", "last night", "anoche", "neighbors", direction="from-target")],
            [{"id": "act-es-d1-choose", "type": "choose", "title": "Pick the preterite form",
              "instructions": "Each sentence is about a finished moment. Pick the form that fits.",
              "items": [
                  choose("item-es-d1-c1", "Ayer ___ tres correos al equipo.", ["envié", "envío", "enviaba"], "envié", "work",
                         "A finished action yesterday takes the preterite."),
                  choose("item-es-d1-c2", "La reunión ___ a las nueve en punto.", ["empezó", "empieza", "empezaba"], "empezó",
                         "work", "A start at a clock time is a single event: preterite."),
                  choose("item-es-d1-c3", "El tren ___ con veinte minutos de retraso.", ["llegó", "llega", "llegaba"], "llegó",
                         "travel", "One arrival, already over: preterite, él form.")]},
             {"id": "act-es-d1-rewrite", "type": "rewrite", "title": "Move it to the past",
              "instructions": "Rewrite the sentence so it happened in the past. Start with the words given.",
              "items": [
                  rewrite("item-es-d1-r1", "Hoy hablo con mi jefa.", "Ayer", ["Ayer hablé con mi jefa."], "hablé", "work",
                          "Ayer marks a finished day, so hablo becomes the preterite."),
                  rewrite("item-es-d1-r2", "Hoy cocino arroz para la cena.", "El sábado",
                          ["El sábado cociné arroz para la cena."], "cociné", "food",
                          "One meal on one day: preterite, yo form.")]},
             {"id": "act-es-d1-dialogue", "type": "dialogue", "title": "Monday at the office",
              "instructions": "Fill each gap with the right form of the verb in brackets.",
              "context": "Monday morning, by the coffee machine.",
              "items": [
                  line("item-es-d1-d1", "Marta", "¡Hola! ¿Qué tal el fin de semana?", "work"),
                  line("item-es-d1-d2", "You", "Muy bien. El sábado ___ al cine con unos amigos.", "work", "ir", ["fuimos"],
                       "fuimos", "We went: ir in the preterite, nosotros form."),
                  line("item-es-d1-d3", "Marta", "¡Qué bien! ¿Y el domingo?", "work"),
                  line("item-es-d1-d4", "You", "El domingo ___ todo el día en casa.", "work", "descansar", ["descansé"],
                       "descansé", "A whole finished day: preterite, yo form.")]}],
            [{"id": "jrn-es-d1-weekend", "when": "daily",
              "prompt": "¿Qué hiciste el fin de semana pasado? Escribe tres o cuatro frases.",
              "promptGloss": "What did you do last weekend? Write three or four sentences.",
              "suggestedLength": "3 to 4 sentences", "targetStructures": ["preterite"], "track": "neighbors"},
             es_after_class(1)],
            (10, 5, 10), first_day=True),

    session(ES, "2026-12-02", "preterite",
            "Some common verbs change their stem in the preterite. Learn them as a set: hacer, tener, estar and poder.",
            [{"label": "hacer: hic-", "example": "the él form is spelled with z"},
             {"label": "tener: tuv-, estar: estuv-, poder: pud-"}],
            "Irregular preterite stems take endings without accents: -e, -iste, -o, -imos, -ieron. "
            "hacer: hice, hiciste, hizo. tener: tuve, tuviste, tuvo. estar: estuve, estuviste, estuvo. "
            "poder: pude, pudiste, pudo. haber has one useful form here: hubo (there was).",
            [card("card-es-recibo", "the receipt (at a shop)", "el recibo", "recibo", "food",
                  ["a masculine noun", "related to recibir"], purpose="capture", captureRef="cap-20261201-1912-a1b2"),
             card("card-es-pret-hice", "I did the grocery shopping on Friday.", "Hice la compra el viernes.", "hice", "food",
                  ["hacer is irregular in the preterite", "the stem changes to hic-"]),
             card("card-es-pret-tuvimos", "We had a meeting with the new client.", "Tuvimos una reunión con el cliente nuevo.",
                  "tuvimos", "work", ["tener is irregular: tuv-", "nosotros form"]),
             card("card-es-pret-estuve", "I was in Valencia for three days.", "Estuve en Valencia tres días.", "estuve",
                  "travel", ["estar, a finished period", "the stem is estuv-"]),
             card("card-es-err-cocine", "I cooked rice for dinner on Saturday.", "El sábado cociné arroz para la cena.",
                  "cociné", "food", ["one meal on one day", "the verb is cocinar"], purpose="error-return",
                  errorRef="err-es-cocine-imperfect")],
            [{"id": "act-es-d2-choose", "type": "choose", "title": "Irregular stems",
              "instructions": "Pick the correct preterite form.",
              "items": [
                  choose("item-es-d2-c1", "¿___ terminar el proyecto a tiempo?", ["Pudiste", "Podiste", "Puedes"], "Pudiste",
                         "work", "poder has the stem pud- in the preterite."),
                  choose("item-es-d2-c2", "El equipo ___ un buen trabajo este mes.", ["hizo", "hació", "hace"], "hizo", "work",
                         "hacer is irregular; the él form is spelled with z to keep the sound."),
                  choose("item-es-d2-c3", "Nosotros ___ en el hotel dos noches.", ["estuvimos", "estamos", "estábamos"],
                         "estuvimos", "travel", "Two nights, now over: preterite of estar.")]},
             {"id": "act-es-d2-rewrite", "type": "rewrite", "title": "Yesterday and last Friday",
              "instructions": "Rewrite the sentence in the past, starting with the words given.",
              "items": [
                  rewrite("item-es-d2-r1", "Tengo una llamada con el proveedor.", "Ayer",
                          ["Ayer tuve una llamada con el proveedor."], "tuve", "work", "tener becomes tuve in the preterite."),
                  rewrite("item-es-d2-r2", "Mis vecinos hacen una fiesta.", "El viernes",
                          ["El viernes mis vecinos hicieron una fiesta."], "hicieron", "neighbors",
                          "ellos form of hacer in the preterite.")]},
             {"id": "act-es-d2-dialogue", "type": "dialogue", "title": "Back from a trip",
              "instructions": "Fill each gap with the right form of the verb in brackets.",
              "context": "A colleague asks about your trip.",
              "items": [
                  line("item-es-d2-d1", "Luis", "¿Qué tal el viaje a Valencia?", "travel"),
                  line("item-es-d2-d2", "You", "Genial, aunque ___ mucho tráfico el primer día.", "travel", "haber", ["hubo"],
                       "hubo", "There was, as a single event: hubo."),
                  line("item-es-d2-d3", "Luis", "¿Y el hotel?", "travel"),
                  line("item-es-d2-d4", "You", "Muy cómodo. Ya ___ a la oficina con energía.", "work", "volver", ["volví"],
                       "volví", "I came back: preterite, yo form.")]}],
            [{"id": "jrn-es-d2-problem", "when": "daily",
              "prompt": "Cuenta un problema que tuviste en el trabajo y cómo lo resolviste.",
              "promptGloss": "Describe a problem you had at work and how you solved it.",
              "suggestedLength": "4 to 5 sentences", "targetStructures": ["preterite", "irregular stems"], "track": "work"},
             es_after_class(2)],
            (10, 5, 10)),

    session(ES, "2026-12-03", "imperfect",
            "Use the imperfect for background, habits and how things used to be. "
            "Regular -ar verbs take -aba and -er or -ir verbs take -ía.",
            [{"label": "-ar verbs: -aba", "example": "cantar: canto, cantaba"},
             {"label": "-er and -ir verbs: -ía", "example": "leer: leo, leía"}],
            "Only three verbs are irregular in the imperfect: ser (era, éramos), ir (iba, íbamos) and ver (veía). "
            "A useful pattern: the imperfect sets the scene and the preterite interrupts it. "
            "Mientras hablaba, sonó el teléfono.",
            [card("card-es-imp-trabajaba", "When I was young, I worked in a bakery.",
                  "Cuando era joven, trabajaba en una panadería.", "trabajaba", "work",
                  ["a habit in the past", "the verb is trabajar"]),
             card("card-es-imp-viviamos", "We used to live near the beach.", "Vivíamos cerca de la playa.", "vivíamos",
                  "neighbors", ["nosotros, used to", "the verb is vivir"]),
             card("card-es-imp-hacia", "It was cold and it was raining.", "Hacía frío y llovía.", "hacía", "travel",
                  ["weather uses hacer", "background, not an event"]),
             card("card-es-imp-ibamos", "Every summer we went to the mountains.", "Cada verano íbamos a la montaña.",
                  "íbamos", "travel", ["ir is irregular in this tense", "nosotros form"])],
            [{"id": "act-es-d3-choose", "type": "choose", "title": "Background or event?",
              "instructions": "Pick the form that fits: a habit or background, or a single event.",
              "items": [
                  choose("item-es-d3-c1", "Antes, la oficina ___ en el centro.", ["estaba", "estuvo", "está"], "estaba",
                         "work", "How things were before: imperfect."),
                  choose("item-es-d3-c2", "De pequeño, siempre ___ con mis abuelos los domingos.", ["comía", "comí", "como"],
                         "comía", "food", "siempre plus a childhood habit: imperfect."),
                  choose("item-es-d3-c3", "Mientras el jefe ___, sonó el teléfono.", ["hablaba", "habló", "habla"],
                         "hablaba", "work", "The ongoing scene that gets interrupted takes the imperfect.")]},
             {"id": "act-es-d3-rewrite", "type": "rewrite", "title": "How it used to be",
              "instructions": "Rewrite the sentence about the past, starting with the word given.",
              "items": [
                  rewrite("item-es-d3-r1", "Ahora uso el tren para ir al trabajo.", "Antes",
                          ["Antes usaba el tren para ir al trabajo."], "usaba", "work", "A past habit: imperfect, yo form."),
                  rewrite("item-es-d3-r2", "Ahora mis vecinos tienen un perro.", "Antes",
                          ["Antes mis vecinos tenían un perro."], "tenían", "neighbors",
                          "A past state: imperfect, ellos form.")]},
             {"id": "act-es-d3-dialogue", "type": "dialogue", "title": "The early days",
              "instructions": "Fill each gap with the right form of the verb in brackets.",
              "context": "A new colleague asks about the company's first years.",
              "items": [
                  line("item-es-d3-d1", "Ana", "¿Cómo era la empresa al principio?", "work"),
                  line("item-es-d3-d2", "You", "Muy pequeña. Solo ___ cinco personas.", "work", "ser", ["éramos"], "éramos",
                       "ser is irregular in the imperfect: éramos."),
                  line("item-es-d3-d3", "Ana", "¿Y dónde trabajaban?", "work"),
                  line("item-es-d3-d4", "You", "En un garaje. No ___ oficina propia.", "work", "tener", ["teníamos"],
                       "teníamos", "A past state: imperfect, nosotros form.")]}],
            [{"id": "jrn-es-d3-barrio", "when": "daily",
              "prompt": "¿Cómo era tu barrio cuando eras pequeño o pequeña? Describe tres cosas.",
              "promptGloss": "What was your neighborhood like when you were a child? Describe three things.",
              "suggestedLength": "3 to 5 sentences", "targetStructures": ["imperfect"], "track": "neighbors"},
             es_after_class(3)],
            (10, 5, 10)),

    session(ES, "2026-12-04", "future",
            "For plans, use a form of ir, then a, then the infinitive. The simple future adds its endings to the whole infinitive.",
            [{"label": "ir + a + infinitive", "example": "for plans already decided"},
             {"label": "future: -é, -ás, -á, -emos, -án", "example": "hablar: hablo, hablaré"}],
            "Irregular future stems: salir becomes saldr-, tener becomes tendr-, hacer becomes har-, poder becomes podr-. "
            "Both forms are fine for plans; the simple future sounds a little more formal or more certain.",
            [card("card-es-fut-escribire", "I'll write to you tomorrow with the details.",
                  "Le escribiré mañana con los detalles.", "escribiré", "work",
                  ["a polite promise in an email", "the verb is escribir"], purpose="capture",
                  captureRef="cap-20261202-2040-c3d4"),
             card("card-es-fut-voy-a-llamar", "I'm going to call the bank.", "Voy a llamar al banco.", "voy a llamar",
                  "work", ["ir + a + infinitive", "the verb is llamar"]),
             card("card-es-fut-vamos-a-cenar", "We're going to have dinner at a new restaurant.",
                  "Vamos a cenar en un restaurante nuevo.", "vamos a cenar", "food",
                  ["a plan for us", "the verb is cenar"]),
             card("card-es-fut-saldra", "The flight will leave at eight.", "El vuelo saldrá a las ocho.", "saldrá",
                  "travel", ["salir is irregular in the future", "the stem is saldr-"]),
             card("card-es-fut-tendremos", "We will have more time next week.", "Tendremos más tiempo la próxima semana.",
                  "tendremos", "work", ["tener is irregular in the future", "nosotros form"])],
            [{"id": "act-es-d4-choose", "type": "choose", "title": "Plans and predictions",
              "instructions": "Pick the form that talks about the future.",
              "items": [
                  choose("item-es-d4-c1", "Mañana mis compañeros ___ a presentar el informe.", ["van", "vamos", "fueron"],
                         "van", "work", "ellos form of ir, then a and the infinitive."),
                  choose("item-es-d4-c2", "El año que viene ___ un curso de cocina.", ["haré", "hago", "hice"], "haré",
                         "food", "hacer has the future stem har-."),
                  choose("item-es-d4-c3", "Creo que ___ mucho calor en la playa.", ["hará", "hace", "hizo"], "hará",
                         "travel", "A prediction about weather: future of hacer.")]},
             {"id": "act-es-d4-rewrite", "type": "rewrite", "title": "From today to tomorrow",
              "instructions": "Rewrite the sentence about the future, starting with the words given.",
              "items": [
                  rewrite("item-es-d4-r1", "Hoy termino el presupuesto.", "Mañana",
                          ["Mañana terminaré el presupuesto.", "Mañana voy a terminar el presupuesto."], "terminaré",
                          "work", "Either the simple future or ir a + infinitive works here."),
                  rewrite("item-es-d4-r2", "Este año visito a mis vecinos de Chile.", "El año que viene",
                          ["El año que viene visitaré a mis vecinos de Chile.",
                           "El año que viene voy a visitar a mis vecinos de Chile."], "visitaré", "neighbors",
                          "A plan for next year: future, yo form.")]},
             {"id": "act-es-d4-dialogue", "type": "dialogue", "title": "Planning the week",
              "instructions": "Fill each gap with a future form of the verb in brackets.",
              "context": "Your manager asks about the week ahead.",
              "items": [
                  line("item-es-d4-d1", "Carmen", "¿Qué planes tienes para esta semana?", "work"),
                  line("item-es-d4-d2", "You", "El lunes ___ con el equipo de ventas.", "work", "reunirse",
                       ["me reuniré", "me voy a reunir", "voy a reunirme"], "me reuniré",
                       "reunirse keeps its pronoun: me reuniré."),
                  line("item-es-d4-d3", "Carmen", "Perfecto. ¿Y el informe?", "work"),
                  line("item-es-d4-d4", "You", "Lo ___ el jueves por la tarde.", "work", "enviar",
                       ["enviaré", "voy a enviar"], "enviaré", "A promise about Thursday: future, yo form.")]}],
            [{"id": "jrn-es-d4-planes", "when": "daily",
              "prompt": "¿Qué planes tienes para el fin de semana que viene? Escribe tres o cuatro frases.",
              "promptGloss": "What are your plans for next weekend? Write three or four sentences.",
              "suggestedLength": "3 to 4 sentences", "targetStructures": ["ir a + infinitive", "future"],
              "track": "neighbors"},
             es_after_class(4)],
            (10, 5, 10)),

    session(ES, "2026-12-05", "advice",
            "Use deber plus an infinitive for advice and tener que plus an infinitive for what is required. "
            "For a friendly command to one person, use the él or ella form of the present.",
            [{"label": "deber + infinitive", "example": "for advice"},
             {"label": "friendly command = él form", "example": "mirar: mira, escuchar: escucha"}],
            "Irregular tú commands to learn as a set: haz (hacer), ven (venir), pon (poner), ten (tener), "
            "di (decir), ve (ir), sé (ser). Deberías is softer than debes.",
            [card("card-es-err-ir-a", "We're going to cook a paella.", "Vamos a cocinar una paella.", "a cocinar", "food",
                  ["ir + a + infinitive", "do not drop the little word"], purpose="error-return",
                  errorRef="err-es-ir-a-missing-a"),
             card("card-es-cons-deberias", "You should rest more.", "Deberías descansar más.", "deberías", "neighbors",
                  ["soft advice", "the verb is deber"]),
             card("card-es-cons-tengo-que", "I have to send the invoice today.", "Tengo que enviar la factura hoy.",
                  "tengo que", "work", ["an obligation", "the verb is tener"]),
             card("card-es-cons-prueba", "Try the soup, it's delicious! (to a friend)", "¡Prueba la sopa, está deliciosa!",
                  "prueba", "food", ["a friendly command", "the verb is probar"]),
             card("card-es-cons-pregunta", "Pregunta en la recepción.", "Ask at the front desk.", "pregunta", "travel",
                  direction="from-target")],
            [{"id": "act-es-d5-choose", "type": "choose", "title": "Advice or obligation?",
              "instructions": "Pick the form that fits the situation.",
              "items": [
                  choose("item-es-d5-c1", "Para el viaje de trabajo, ___ llevar el pasaporte.",
                         ["tienes que", "tienes", "hay"], "tienes que", "work",
                         "A real requirement takes tener que plus an infinitive."),
                  choose("item-es-d5-c2", "Si estás cansado, ___ dormir más.", ["debes", "tienes", "hay"], "debes",
                         "neighbors", "Advice: deber plus an infinitive, with no que."),
                  choose("item-es-d5-c3", "En la reunión, ___ despacio y claro.", ["habla", "hablas", "hablar"], "habla",
                         "work", "A friendly command to one person uses the él form.")]},
             {"id": "act-es-d5-rewrite", "type": "rewrite", "title": "Make it a friendly command",
              "instructions": "Rewrite the advice as a command to a friend, starting with the words given.",
              "items": [
                  rewrite("item-es-d5-r1", "Necesitas revisar el contrato.", "Por favor,",
                          ["Por favor, revisa el contrato."], "revisa", "work", "Command to one person: the él form of revisar."),
                  rewrite("item-es-d5-r2", "Necesitas comer más verdura.", "Por favor,",
                          ["Por favor, come más verdura."], "come", "food", "Command to one person: the él form of comer.")]},
             {"id": "act-es-d5-dialogue", "type": "dialogue", "title": "Tips for a new colleague",
              "instructions": "Fill each gap with a friendly command of the verb in brackets.",
              "context": "A new colleague asks you for tips.",
              "items": [
                  line("item-es-d5-d1", "Diego", "Es mi primera semana. ¿Algún consejo?", "work"),
                  line("item-es-d5-d2", "You", "Claro. ___ a todo el equipo el primer día.", "work", "saludar", ["Saluda"],
                       "saluda", "Command to one person: él form of saludar."),
                  line("item-es-d5-d3", "Diego", "¿Y con el jefe?", "work"),
                  line("item-es-d5-d4", "You", "___ preguntas, a él le gusta explicar.", "work", "hacer", ["Haz"], "haz",
                       "hacer has a short irregular command: haz.")]}],
            [{"id": "jrn-es-d5-consejos", "when": "daily",
              "prompt": "Una amiga empieza un trabajo nuevo. Escríbele tres consejos.",
              "promptGloss": "A friend is starting a new job. Write her three pieces of advice.",
              "suggestedLength": "3 sentences", "targetStructures": ["deber", "tener que", "tú commands"], "track": "work"},
             es_after_class(5)],
            (10, 5, 10)),
    # Day 6 shows what the nightly agent writes from a note with an image: the learner attached a photo of a
    # set-menu board on day 5 (tools/make_sample_image.py draws it). Cards with purpose "capture" carry the
    # note's id. The board's formal commands lead on to usted commands for customers and clients.
    session(ES, "2026-12-06", "advice",
            "Signs, menus and polite requests to a client use usted commands. Swap the vowel: -ar verbs end in -e "
            "(hablar: hable) and -er or -ir verbs end in -a (comer: coma).",
            [{"label": "usted command: swap the vowel", "example": "hablar: hable, comer: coma"}],
            "Usted commands come from the yo form of the present, so irregular stems carry over: tengo gives tenga, "
            "hago gives haga. Put pronouns on the end: dígame, siéntese.",
            [card("card-es-err-deber", "You shouldn't work late every day.", "No deberías trabajar tarde todos los días.",
                  "deberías trabajar", "work", ["advice with deber", "no little word before the infinitive"],
                  purpose="error-return", errorRef="err-es-deber-de"),
             card("card-es-menu-plato-fuerte", "the main course (on a set menu)", "el plato fuerte", "plato fuerte", "food",
                  ["two words: a dish and an adjective", "it comes after the soup"], purpose="capture", captureRef="cap-20261205-2010-b7c8"),
             card("card-es-menu-postre", "dessert", "el postre", "postre", "food",
                  ["a masculine noun", "flan is one"], purpose="capture", captureRef="cap-20261205-2010-b7c8"),
             card("card-es-menu-pida", "Order the sweet bread of the day! (to a customer)", "¡Pida el pan dulce del día!",
                  "pida", "food", ["a formal command", "the verb is pedir"], purpose="capture", captureRef="cap-20261205-2010-b7c8"),
             card("card-es-menu-pregunte", "Ask about the meat-free options. (to a customer)",
                  "Pregunte por las opciones sin carne.", "pregunte", "food", ["a formal command", "the verb is preguntar"],
                  purpose="capture", captureRef="cap-20261205-2010-b7c8"),
             card("card-es-menu-abierto", "Abierto de lunes a sábado.", "Open Monday to Saturday.", "abierto", "travel",
                  direction="from-target", purpose="capture", captureRef="cap-20261205-2010-b7c8"),
             card("card-es-usted-envie", "Send the report today, please. (to a client)", "Envíe el informe hoy, por favor.",
                  "envíe", "work", ["a formal command", "the verb is enviar"])],
            [{"id": "act-es-d6-choose", "type": "choose", "title": "Formal or friendly?",
              "instructions": "Pick the form that fits who you are talking to.",
              "items": [
                  choose("item-es-d6-c1", "Para beber hay agua ___ de jamaica.", ["fresca", "fría", "dulce"], "fresca",
                         "food", "Agua fresca is a drink of water blended with fruit or flowers."),
                  choose("item-es-d6-c2", "Señora Ruiz, ___ aquí, por favor.", ["firme", "firma", "firmar"], "firme",
                         "work", "A formal command to one person: firmar swaps its vowel."),
                  choose("item-es-d6-c3", "Licenciado, ___ un momento, por favor.", ["espere", "espera", "esperar"], "espere",
                         "work", "Formal command of esperar: the -ar verb ends in -e.")]},
             {"id": "act-es-d6-rewrite", "type": "rewrite", "title": "Make it a polite request",
              "instructions": "Rewrite each sentence as a formal command, starting with the words given.",
              "items": [
                  rewrite("item-es-d6-r1", "Usted necesita llamar al proveedor.", "Por favor,",
                          ["Por favor, llame al proveedor."], "llame", "work", "Formal command of llamar: the -ar verb ends in -e."),
                  rewrite("item-es-d6-r2", "Usted necesita probar el flan.", "Por favor,",
                          ["Por favor, pruebe el flan."], "pruebe", "food", "probar keeps its stem change: pruebe.")]},
             {"id": "act-es-d6-dialogue", "type": "dialogue", "title": "Lunch at a fonda",
              "instructions": "Fill each gap with the word in brackets in the right form.",
              "context": "You order the set menu at a small restaurant.",
              "items": [
                  line("item-es-d6-d1", "Mesero", "Buenas tardes. ¿Qué le traigo?", "food"),
                  line("item-es-d6-d2", "You", "El menú del día, por favor. De primer ___, la sopa de tortilla.", "food",
                       None, ["tiempo"], "tiempo", "On a set menu the courses are tiempos: primer tiempo is the starter."),
                  line("item-es-d6-d3", "Mesero", "Muy bien. Mañana tenemos menú especial.", "travel"),
                  line("item-es-d6-d4", "You", "¿A qué hora ___ mañana?", "travel", "abrir", ["abren"], "abren",
                       "abrir in the ellos form: abren.")]}],
            [{"id": "jrn-es-d6-menu", "when": "daily",
              "prompt": "Escribe el menú del día de un restaurante inventado, con dos instrucciones formales para los clientes.",
              "promptGloss": "Write the set menu of a made-up restaurant, with two formal instructions for its customers.",
              "suggestedLength": "4 to 6 lines", "targetStructures": ["usted commands", "menu words"], "track": "food"},
             es_after_class(6)],
            (10, 5, 10)),
]
ES_SESSIONS[-1]["_note"] = ("Sample of a session built from a note with an image: the cards with purpose capture come from "
                            "cap-20261205-2010-b7c8 (a set-menu board). Written for this repository, not by a live agent run.")


# What the fictional learner did each day. Items not listed here were answered right on the first try.
ES_DAYS = {
    "2026-12-01": {
        "grades": {"card-es-pret-llame": "good", "card-es-pret-terminaste": "hard", "card-es-pret-compro": "good",
                   "card-es-pret-fui": "again", "card-es-pret-comimos": "good", "card-es-anoche": "easy"},
        "responses": {"item-es-d1-c2": ("empezaba", "wrong"),
                      "item-es-d1-r2": ("El sábado cocinaba arroz para la cena.", "not-matched")},
        "journal": ("jrn-es-d1-weekend",
                    "El sábado yo fui a la playa con mi hermana. Nosotros comemos pescado y caminamos mucho. "
                    "El domingo yo estudié español y miré una película."),
        "captures": [{"id": "cap-20261201-1912-a1b2", "kind": "forgot-word", "text": "the word for receipt (at a shop)",
                      "track": "food", "at": (19, 12)}],
        "minutes": 31,
    },
    "2026-12-02": {
        "grades": {"card-es-recibo": "good", "card-es-pret-hice": "good", "card-es-pret-tuvimos": "hard",
                   "card-es-pret-estuve": "good", "card-es-err-cocine": "good", "card-es-pret-fui": "good"},
        "responses": {"item-es-d2-c1": ("Podiste", "wrong")},
        "journal": ("jrn-es-d2-problem",
                    "La semana pasada tuve un problema con un proveedor. El envío no llegó a tiempo y el cliente estaba "
                    "enojado. Llamé al proveedor y él decía que el camión tenía un problema. Al final resolvimos el "
                    "problema y el cliente recibió todo en el lunes."),
        "captures": [{"id": "cap-20261202-2040-c3d4", "kind": "want-to-say",
                      "text": "How do I say 'I'll get back to you tomorrow' in an email?", "track": "work", "at": (20, 40)}],
        "minutes": 28,
    },
    "2026-12-03": {
        "grades": {"card-es-imp-trabajaba": "good", "card-es-imp-viviamos": "easy", "card-es-imp-hacia": "hard",
                   "card-es-imp-ibamos": "again", "card-es-pret-tuvimos": "good"},
        "responses": {"item-es-d3-c3": ("habló", "wrong"),
                      "item-es-d3-r2": ("Antes mis vecinos tenian un perro.", "right-accent-missing")},
        "journal": ("jrn-es-d3-barrio",
                    "Cuando era pequeño, mi barrio era muy tranquilo. Había un parque grande y los niños jugaron allí "
                    "todas las tardes. Mi vecino tenía una tienda pequeña y siempre me daba caramelos."),
        "captures": [],
        "minutes": 33,
    },
    "2026-12-04": {
        "grades": {"card-es-fut-escribire": "good", "card-es-fut-voy-a-llamar": "easy", "card-es-fut-vamos-a-cenar": "good",
                   "card-es-fut-saldra": "hard", "card-es-fut-tendremos": "good", "card-es-imp-ibamos": "good"},
        "responses": {"item-es-d4-d2": ("me voy a reunir", "right"),
                      "item-es-d4-r2": ("El año que viene voy visitar a mis vecinos de Chile.", "not-matched")},
        "journal": ("jrn-es-d4-planes",
                    "El sábado voy a visitar a mi tía en el campo. Vamos cocinar una paella y luego vamos a caminar "
                    "por el río. El domingo iré al cine si no llueve, y después voy descansar en casa."),
        "captures": [{"id": "cap-20261204-1830-e5f6", "kind": "struggle-with",
                      "text": "When do I use deber and when tener que?", "track": "work", "at": (18, 30)}],
        "minutes": 30,
    },
    "2026-12-05": {
        "grades": {"card-es-err-ir-a": "good", "card-es-cons-deberias": "good", "card-es-cons-tengo-que": "easy",
                   "card-es-cons-prueba": "good", "card-es-cons-pregunta": "good", "card-es-fut-saldra": "good"},
        "responses": {"item-es-d5-c2": ("tienes", "wrong")},
        "journal": ("jrn-es-d5-consejos",
                    "Primero, debes llegar temprano la primera semana. Segundo, tienes que preguntar cuando no entiendes "
                    "algo. Tercero, no deberías de trabajar hasta tarde todos los días."),
        "captures": [{"id": "cap-20261205-2010-b7c8", "kind": "drill-this", "text": "Lunch menu near the office. Drill the words I didn't know.",
                      "track": "food", "at": (20, 10),
                      "images": [{"path": "answers/images/2026-12-05/cap-20261205-2010-b7c8-1.jpg",
                                  "caption": "The board by the door"}]}],
        "minutes": 29,
    },
}

ES_CORRECTIONS = {
    "2026-12-01": {
        "journal": [{"promptId": "jrn-es-d1-weekend",
                     "corrected": "El sábado yo fui a la playa con mi hermana. Nosotros comimos pescado y caminamos mucho. "
                                  "El domingo yo estudié español y vi una película.",
                     "fixes": [{"wrong": "comemos", "right": "comimos",
                                "reason": "A finished meal on Saturday takes the preterite, not the present.",
                                "errorType": "tense-choice"},
                               {"wrong": "miré una película", "right": "vi una película",
                                "reason": "Spanish uses ver for watching a film; mirar is closer to look at.",
                                "errorType": "vocabulary"}],
                     "praise": "The time words (el sábado, el domingo) make the order of the weekend easy to follow."}],
        "responses": [{"itemId": "item-es-d1-r2", "result": "wrong", "right": "El sábado cociné arroz para la cena.",
                       "reason": "One meal on one day is a finished event: cociné. Cocinaba describes a habit.",
                       "errorType": "tense-choice"}],
        "newErrors": ["err-es-cocine-imperfect"],
        "captureReplies": [{"captureId": "cap-20261201-1912-a1b2", "status": "built", "note": "Card added: el recibo.",
                            "sessionDate": "2026-12-02"}],
    },
    "2026-12-02": {
        "journal": [{"promptId": "jrn-es-d2-problem",
                     "corrected": "La semana pasada tuve un problema con un proveedor. El envío no llegó a tiempo y el "
                                  "cliente estaba enojado. Llamé al proveedor y él dijo que el camión tenía un problema. "
                                  "Al final resolvimos el problema y el cliente recibió todo el lunes.",
                     "fixes": [{"wrong": "decía", "right": "dijo",
                                "reason": "He said it once, on the call: a single event takes the preterite.",
                                "errorType": "tense-choice"},
                               {"wrong": "en el lunes", "right": "el lunes",
                                "reason": "Days of the week take el with no preposition: el lunes means on Monday.",
                                "errorType": "preposition"}],
                     "praise": "Good mix of tenses: estaba and tenía set the scene while llegó and resolvimos move the story."}],
        "responses": [],
        "newErrors": ["err-es-en-before-day"],
        "captureReplies": [{"captureId": "cap-20261202-2040-c3d4", "status": "queued",
                            "note": "Planned for the session on Dec 4, with plans and the future.",
                            "sessionDate": "2026-12-04"}],
    },
    "2026-12-03": {
        "journal": [{"promptId": "jrn-es-d3-barrio",
                     "corrected": "Cuando era pequeño, mi barrio era muy tranquilo. Había un parque grande y los niños "
                                  "jugaban allí todas las tardes. Mi vecino tenía una tienda pequeña y siempre me daba caramelos.",
                     "fixes": [{"wrong": "jugaron", "right": "jugaban",
                                "reason": "Todas las tardes marks a habit, so the imperfect fits.",
                                "errorType": "tense-choice"}],
                     "praise": "Había, tenía and daba paint the background exactly the way the imperfect should."}],
        "responses": [],
        "newErrors": [],
    },
    "2026-12-04": {
        "journal": [{"promptId": "jrn-es-d4-planes",
                     "corrected": "El sábado voy a visitar a mi tía en el campo. Vamos a cocinar una paella y luego vamos "
                                  "a caminar por el río. El domingo iré al cine si no llueve, y después voy a descansar en casa.",
                     "fixes": [{"wrong": "Vamos cocinar", "right": "Vamos a cocinar",
                                "reason": "ir always needs a before the infinitive: vamos a cocinar.",
                                "errorType": "preposition"},
                               {"wrong": "voy descansar", "right": "voy a descansar",
                                "reason": "The same pattern: voy a plus the infinitive.",
                                "errorType": "preposition"}],
                     "praise": "Si no llueve is a natural way to make a plan depend on the weather."}],
        "responses": [{"itemId": "item-es-d4-r2", "result": "wrong",
                       "right": "El año que viene voy a visitar a mis vecinos de Chile.",
                       "reason": "The plan form needs a after the verb ir: voy a visitar.", "errorType": "preposition"}],
        "newErrors": ["err-es-ir-a-missing-a"],
        "captureReplies": [{"captureId": "cap-20261204-1830-e5f6", "status": "built",
                            "note": "Covered in the Dec 5 session: deber for advice, tener que for requirements.",
                            "sessionDate": "2026-12-05"}],
    },
    "2026-12-05": {
        "journal": [{"promptId": "jrn-es-d5-consejos",
                     "corrected": "Primero, debes llegar temprano la primera semana. Segundo, tienes que preguntar cuando "
                                  "no entiendes algo. Tercero, no deberías trabajar hasta tarde todos los días.",
                     "fixes": [{"wrong": "deberías de trabajar", "right": "deberías trabajar",
                                "reason": "For advice, deber goes straight to the infinitive with no de.",
                                "errorType": "preposition"}],
                     "praise": "Primero, segundo, tercero give the advice a clear shape."}],
        "responses": [],
        "newErrors": ["err-es-deber-de"],
        "captureReplies": [{"captureId": "cap-20261205-2010-b7c8", "status": "built",
                            "note": "Five cards from your menu photo are in the Dec 6 session, plus usted commands like the ones on the board.",
                            "sessionDate": "2026-12-06",
                            "fromImages": ["menú del día", "primer tiempo", "plato fuerte", "postre", "agua fresca",
                                           "¡Pida el pan dulce del día!", "Pregunte por las opciones sin carne.",
                                           "abierto de lunes a sábado", "usted commands: pida, pregunte"]}],
    },
}

ES_ERROR_LOG = {
    "schemaVersion": 2, "kind": "error-log", "courseId": ES,
    "_note": "Written and read by the nightly agent only. Each entry returns as an error-return card.",
    "entries": [
        {"id": "err-es-cocine-imperfect", "first": "2026-12-01", "errorType": "tense-choice",
         "wrong": "cocinaba", "right": "cociné", "returnedOn": ["2026-12-02"]},
        {"id": "err-es-en-before-day", "first": "2026-12-02", "errorType": "preposition",
         "wrong": "en el lunes", "right": "el lunes", "returnedOn": []},
        {"id": "err-es-ir-a-missing-a", "first": "2026-12-04", "errorType": "preposition",
         "wrong": "vamos cocinar", "right": "vamos a cocinar", "returnedOn": ["2026-12-05"]},
        {"id": "err-es-deber-de", "first": "2026-12-05", "errorType": "preposition",
         "wrong": "deberías de trabajar", "right": "deberías trabajar", "returnedOn": []},
    ],
}


def answers_for(course, s, day):
    d = s["date"]
    reviews, minute = [], 0
    for cid, grade in day["grades"].items():
        reviews.append({"itemId": cid, "at": stamp(d, 19, minute), "grade": grade, "deck": "today",
                        "hintsUsed": 1 if grade in ("hard", "again") else 0})
        minute += 1
    responses = []
    for a in s["activities"]:
        for i in a["items"]:
            if "answer" not in i and "accept" not in i:
                continue
            given, result = day["responses"].get(i["id"], (i.get("answer") or i["accept"][0], "right"))
            responses.append({"itemId": i["id"], "at": stamp(d, 19, 10 + len(responses)), "response": given,
                              "result": result, "attempt": 1})
    pid, text = day["journal"]
    out = {"schemaVersion": 2, "kind": "answers", "courseId": course, "sessionDate": d, "device": "iphone",
           "appVersion": "1.0 (1)", "updated": stamp(d, 19, 45), "minutes": day["minutes"], "classToday": False,
           "reviews": reviews, "responses": responses,
           "journal": [{"promptId": pid, "at": stamp(d, 19, 40), "text": text}]}
    if day["captures"]:
        out["captures"] = [dict({"id": c["id"], "at": stamp(d, *c["at"]), "kind": c["kind"], "text": c["text"],
                                 "track": c["track"]}, **({"images": c["images"]} if "images" in c else {}))
                           for c in day["captures"]]
    return out


def corrections_for(course, date, c):
    out = {"schemaVersion": 2, "kind": "corrections", "courseId": course, "sessionDate": date,
           "generated": f"{date}T23:30:00{TZ}"}
    out.update({k: c[k] for k in ("journal", "responses", "newErrors")})
    if "captureReplies" in c:
        out["captureReplies"] = c["captureReplies"]
    return out


# ---------------------------------------------------------------- French A1 (one day, to prove the app is language-agnostic)

FR = "french-a1"
FR_COURSE = {
    "schemaVersion": 2, "kind": "course", "id": FR, "title": "French A1: first steps",
    "level": "A1", "targetLanguage": "fr-FR", "learnerLanguage": "en-US", "ttsVoice": "fr-FR",
    "timeZone": "America/New_York", "dailyMinutes": 20, "primaryTrack": "cafe",
    "tracks": [{"id": "cafe", "label": "At the café"}, {"id": "getting-around", "label": "Getting around"},
               {"id": "people", "label": "Meeting people"}],
    "modules": [{"id": "hello", "title": "Hello, ordering and asking the way",
                 "grammarFocus": ["je, tu, vous", "avoir and aller in the present"],
                 "vocabularyThemes": ["the café", "the station", "introductions"]}],
    "ui": {"today": "Aujourd'hui", "cards": "Cartes", "activities": "Activités", "journal": "Journal",
           "progress": "Progrès", "greetingMorning": "Bonjour", "greetingAfternoon": "Bon après-midi",
           "greetingEvening": "Bonsoir", "voiceSample": "Bonjour, comment allez-vous ?", "finished": "Terminé !"},
    "license": "CC BY 4.0",
}

FR_SESSIONS = [
    session(FR, "2026-12-01", "hello",
            "French nouns are masculine or feminine, and the article shows which. Je becomes j' before a vowel.",
            [{"label": "le, la, l'", "example": "le café, la table, l'eau"}],
            "Avoir in the present: j'ai, tu as, il a, nous avons, vous avez, ils ont. Aller: je vais, tu vas, il va, "
            "nous allons, vous allez, ils vont. Vous is polite or plural; tu is for friends.",
            [card("card-fr-voudrais", "I would like a coffee, please.", "Je voudrais un café, s'il vous plaît.",
                  "voudrais", "cafe", ["a polite way to order", "the verb is vouloir"]),
             card("card-fr-gare", "Where is the station?", "Où est la gare ?", "la gare", "getting-around",
                  ["a feminine noun", "trains leave from here"]),
             card("card-fr-appelle", "My name is Léa.", "Je m'appelle Léa.", "m'appelle", "people",
                  ["a reflexive verb", "the verb is s'appeler"]),
             card("card-fr-addition", "l'addition", "the check", "l'addition", "cafe", direction="from-target")],
            [{"id": "act-fr-d1-choose", "type": "choose", "title": "Pick the right word",
              "instructions": "Pick the word that completes the sentence.",
              "items": [
                  choose("item-fr-d1-c1", "___ coûte combien ?", ["Ça", "Ce", "Cette"], "Ça", "cafe",
                         "Ça is the everyday word for that or it when you point at something."),
                  choose("item-fr-d1-c2", "J'___ vingt-cinq ans.", ["ai", "suis", "as"], "ai", "people",
                         "French gives your age with avoir: j'ai, I have."),
                  choose("item-fr-d1-c3", "Nous ___ au musée en bus.", ["allons", "allez", "vont"], "allons",
                         "getting-around", "nous form of aller.")]}],
            [{"id": "jrn-fr-d1-moi", "when": "daily",
              "prompt": "Présente-toi en trois phrases : ton prénom, ta ville et ce que tu aimes.",
              "promptGloss": "Introduce yourself in three sentences: your first name, your city and what you like.",
              "suggestedLength": "3 sentences", "targetStructures": ["s'appeler", "habiter", "aimer"], "track": "people"}],
            (8, 6, 6), first_day=True),
]


# ---------------------------------------------------------------- write

def files():
    out = {}
    out[f"{ES}/course.json"] = ES_COURSE
    for s in ES_SESSIONS:
        out[f"{ES}/sessions/{s['date']}.json"] = s
        if s["date"] in ES_DAYS:  # the last day is tomorrow's session: no answers yet
            out[f"{ES}/answers/{s['date']}.json"] = answers_for(ES, s, ES_DAYS[s["date"]])
            out[f"{ES}/corrections/{s['date']}.json"] = corrections_for(ES, s["date"], ES_CORRECTIONS[s["date"]])
    out[f"{ES}/state/error-log.json"] = ES_ERROR_LOG
    out[f"{FR}/course.json"] = FR_COURSE
    for s in FR_SESSIONS:
        out[f"{FR}/sessions/{s['date']}.json"] = s
    out["courses.json"] = {"_note": "Bundled sample courses, in the order the app lists them.", "courses": [ES, FR]}
    return {k: json.dumps(v, ensure_ascii=False, indent=2) + "\n" for k, v in out.items()}


def main(argv):
    want = files()
    if "--check" in argv:
        stale = [k for k, v in want.items() if not (ROOT / k).exists() or (ROOT / k).read_text(encoding="utf-8") != v]
        for k in stale:
            print(f"stale: sample-course/{k}")
        return 1 if stale else 0
    for k, v in want.items():
        p = ROOT / k
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(v, encoding="utf-8")
    print(f"wrote {len(want)} files under sample-course/")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
