"use strict";

const fs = require("fs");
const path = require("path");

function isNonEmptyStr(val) {
  return typeof val === "string" && val.trim().length > 0;
}

function isValidExercise(ex) {
  if (!ex || typeof ex !== "object" || Array.isArray(ex)) return "exercício inválido (não é objeto)";
  if (!isNonEmptyStr(ex.id)) return "exercício sem id válido";
  if (!isNonEmptyStr(ex.q)) return `exercício ${ex.id} com q vazio`;

  if (ex.tipo === "ordenar") {
    if (!Array.isArray(ex.pasos) || ex.pasos.length < 2) {
      return `exercício ${ex.id} (ordenar) sem pasos válidos`;
    }
    return null;
  }
  if (ex.tipo === "parejas") {
    if (
      !Array.isArray(ex.pares) ||
      ex.pares.length < 2 ||
      ex.pares.some((p) => !Array.isArray(p) || p.length !== 2 || !isNonEmptyStr(String(p[0])) || !isNonEmptyStr(String(p[1])))
    ) {
      return `exercício ${ex.id} (parejas) sem pares válidos`;
    }
    return null;
  }
  if (!isNonEmptyStr(ex.a != null ? String(ex.a) : "")) {
    return `exercício ${ex.id} sem resposta 'a' válida`;
  }
  return null;
}

function validateCurriculum(data) {
  const errors = [];
  if (!data || typeof data !== "object" || Array.isArray(data)) {
    return { valid: false, errors: ["Raiz do currículo deve ser um objeto JSON"], stats: null };
  }
  if (data.v !== 1) {
    errors.push(`Versão inválida: esperado v === 1, recebido ${JSON.stringify(data.v)}`);
  }
  if (!Array.isArray(data.courses) || data.courses.length === 0) {
    errors.push("courses deve ser um array não vazio (courses.length > 0)");
    return { valid: false, errors, stats: null };
  }

  const courseIds = new Set();
  const unitIds = new Set();
  const lessonIds = new Set();
  const exerciseIds = new Set();

  let unitCount = 0;
  let lessonCount = 0;
  let exerciseCount = 0;
  let guidebookCount = 0;

  for (const course of data.courses) {
    if (!course || typeof course !== "object" || !isNonEmptyStr(course.id)) {
      errors.push("Curso sem id válido");
      continue;
    }
    if (courseIds.has(course.id)) errors.push(`ID de curso duplicado: ${course.id}`);
    courseIds.add(course.id);

    if (!Array.isArray(course.units) || course.units.length === 0) {
      errors.push(`Curso ${course.id} sem unidades`);
      continue;
    }

    for (const unit of course.units) {
      if (!unit || typeof unit !== "object" || !isNonEmptyStr(unit.id)) {
        errors.push(`Unidade sem id válido no curso ${course.id}`);
        continue;
      }
      if (unitIds.has(unit.id)) errors.push(`ID de unidade duplicado: ${unit.id}`);
      unitIds.add(unit.id);
      unitCount += 1;

      if (!Array.isArray(unit.lessons) || unit.lessons.length === 0) {
        errors.push(`Unidade ${unit.id} sem lições`);
        continue;
      }

      for (const lesson of unit.lessons) {
        if (!lesson || typeof lesson !== "object" || !isNonEmptyStr(lesson.id)) {
          errors.push(`Lição sem id válido na unidade ${unit.id}`);
          continue;
        }
        if (lessonIds.has(lesson.id)) errors.push(`ID de lição duplicado: ${lesson.id}`);
        lessonIds.add(lesson.id);
        lessonCount += 1;

        const gb = lesson.guidebook;
        if (!gb || typeof gb !== "object" || Array.isArray(gb)) {
          errors.push(`Lição ${lesson.id}: guidebook inválido`);
        } else {
          const validBullets =
            Array.isArray(gb.bullets) &&
            gb.bullets.length >= 2 &&
            gb.bullets.length <= 4 &&
            gb.bullets.every((b) => isNonEmptyStr(b));
          if (!validBullets) {
            errors.push(`Lição ${lesson.id}: guidebook.bullets inválido (esperado 2-4 strings não vazias)`);
          }
          if (!isNonEmptyStr(gb.tip)) {
            errors.push(`Lição ${lesson.id}: guidebook.tip inválido`);
          }
          if (validBullets && isNonEmptyStr(gb.tip)) {
            guidebookCount += 1;
          }
        }

        if (!Array.isArray(lesson.exercises)) {
          errors.push(`Lição ${lesson.id} sem array exercises`);
          continue;
        }
        if (lesson.exercises.length < 4 || lesson.exercises.length > 10) {
          errors.push(`Lição ${lesson.id} tem ${lesson.exercises.length} exercícios (esperado 4–10)`);
        }

        for (const ex of lesson.exercises) {
          const exErr = isValidExercise(ex);
          if (exErr) {
            errors.push(`Lição ${lesson.id}: ${exErr}`);
            continue;
          }
          if (exerciseIds.has(ex.id)) {
            errors.push(`ID de exercício duplicado: ${ex.id}`);
          }
          exerciseIds.add(ex.id);
          exerciseCount += 1;
        }
      }
    }
  }

  return {
    valid: errors.length === 0,
    errors,
    stats: {
      courses: data.courses.length,
      units: unitCount,
      lessons: lessonCount,
      exercises: exerciseCount,
      guidebooks: guidebookCount
    }
  };
}

if (require.main === module) {
  const target = process.argv[2]
    ? path.resolve(process.argv[2])
    : path.join(__dirname, "..", "content", "curriculum.json");

  let parsed;
  try {
    parsed = JSON.parse(fs.readFileSync(target, "utf8"));
  } catch (err) {
    console.error(`ERRO ao ler/parsear ${target}: ${err.message}`);
    process.exit(1);
  }

  const res = validateCurriculum(parsed);
  if (!res.valid) {
    console.error(`Currículo inválido (${res.errors.length} erro(s)):`);
    for (const e of res.errors.slice(0, 15)) console.error(` - ${e}`);
    process.exit(1);
  }

  console.log(
    `OK: ${res.stats.courses} cursos, ${res.stats.units} unidades, ${res.stats.lessons} lições, ${res.stats.exercises} exercícios, ${res.stats.guidebooks} guidebooks.`
  );
  process.exit(0);
}

module.exports = { validateCurriculum };
