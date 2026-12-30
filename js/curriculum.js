(function (root, factory) {
  if (typeof module === "object" && module.exports) {
    module.exports = factory();
  } else {
    root.Curriculum = factory();
  }
})(typeof self !== "undefined" ? self : this, function () {
  "use strict";

  var SRS_INTERVALS = [1, 3, 7, 21];
  var DAY_MS = 86400000;
  var PASS_PCT = 80;
  var _curriculum = null;

  function init(data) {
    if (data && typeof data === "object" && Array.isArray(data.courses)) {
      _curriculum = data;
    }
    return _curriculum;
  }

  function normalizeLog(raw) {
    if (!raw || typeof raw !== "object" || Array.isArray(raw)) {
      return { v: 1, eventos: [] };
    }
    if (raw.v != null && raw.v !== 1 && !Array.isArray(raw.eventos)) {
      return { v: 1, eventos: [] };
    }
    var src = Array.isArray(raw.eventos) ? raw.eventos : [];
    var eventos = [];
    for (var i = 0; i < src.length; i++) {
      var ev = src[i];
      if (
        ev &&
        typeof ev === "object" &&
        !Array.isArray(ev) &&
        typeof ev.type === "string" &&
        typeof ev.lessonId === "string"
      ) {
        eventos.push(ev);
      }
    }
    return { v: 1, eventos: eventos };
  }

  function ensureLog(log) {
    if (log && typeof log === "object" && log.v === 1 && Array.isArray(log.eventos)) {
      return log;
    }
    return normalizeLog(log);
  }

  function recordAnswer(log, lessonId, ok, attempt, exType, nowIso) {
    var target = ensureLog(log);
    var att = Number(attempt);
    target.eventos.push({
      type: "answer",
      lessonId: String(lessonId),
      ok: Boolean(ok),
      attempt: Number.isFinite(att) && att > 0 ? att : 1,
      exType: exType ? String(exType) : "mc",
      ts: nowIso || new Date().toISOString()
    });
    return target;
  }

  function recordLessonClose(log, lessonId, correct, total, nowIso) {
    var target = ensureLog(log);
    var tot = Math.max(0, Number(total) || 0);
    var cor = Math.max(0, Math.min(tot, Number(correct) || 0));
    var pct = tot > 0 ? Math.round((cor / tot) * 100) : 0;
    target.eventos.push({
      type: "lesson_close",
      lessonId: String(lessonId),
      correct: cor,
      total: tot,
      pct: pct,
      ts: nowIso || new Date().toISOString()
    });
    return target;
  }

  function getLessonStats(log, lessonId) {
    var norm = log && Array.isArray(log.eventos) ? log : normalizeLog(log);
    var attempts = 0;
    var bestPct = 0;
    var lastPct = 0;
    var srsStep = 0;
    var dueAt = null;

    for (var i = 0; i < norm.eventos.length; i++) {
      var ev = norm.eventos[i];
      if (!ev || ev.type !== "lesson_close" || ev.lessonId !== lessonId) continue;

      attempts += 1;
      var pct =
        typeof ev.pct === "number"
          ? ev.pct
          : ev.total > 0
            ? Math.round((ev.correct / ev.total) * 100)
            : 0;
      lastPct = pct;
      if (pct > bestPct) bestPct = pct;

      if (pct >= PASS_PCT) {
        srsStep = Math.min(SRS_INTERVALS.length - 1, srsStep + 1);
      } else {
        srsStep = 0;
      }

      var tsMs = Date.parse(ev.ts);
      if (Number.isFinite(tsMs)) {
        dueAt = tsMs + SRS_INTERVALS[srsStep] * DAY_MS;
      }
    }

    return {
      attempts: attempts,
      bestPct: bestPct,
      lastPct: lastPct,
      completed: bestPct >= PASS_PCT,
      dueAt: dueAt,
      srsStep: srsStep
    };
  }

  function unitAveragePct(log, unit) {
    if (!unit || !Array.isArray(unit.lessons) || unit.lessons.length === 0) return 0;
    var sum = 0;
    for (var i = 0; i < unit.lessons.length; i++) {
      sum += getLessonStats(log, unit.lessons[i].id).bestPct;
    }
    return sum / unit.lessons.length;
  }

  function isLessonUnlocked(curriculum, log, courseId, unitId, lessonId) {
    var curr = curriculum || _curriculum;
    if (!curr || !Array.isArray(curr.courses)) return false;

    var course = null;
    for (var c = 0; c < curr.courses.length; c++) {
      if (curr.courses[c].id === courseId) {
        course = curr.courses[c];
        break;
      }
    }
    if (!course || !Array.isArray(course.units)) return false;

    var unitIdx = -1;
    var unit = null;
    for (var u = 0; u < course.units.length; u++) {
      if (course.units[u].id === unitId) {
        unitIdx = u;
        unit = course.units[u];
        break;
      }
    }
    if (!unit || !Array.isArray(unit.lessons)) return false;

    for (var p = 0; p < unitIdx; p++) {
      if (unitAveragePct(log, course.units[p]) < PASS_PCT) {
        return false;
      }
    }

    var lessonIdx = -1;
    for (var l = 0; l < unit.lessons.length; l++) {
      if (unit.lessons[l].id === lessonId) {
        lessonIdx = l;
        break;
      }
    }
    if (lessonIdx === -1) return false;
    if (lessonIdx === 0) return true;

    return getLessonStats(log, unit.lessons[lessonIdx - 1].id).completed;
  }

  function getDueLessons(curriculum, log, nowMs) {
    var curr = curriculum || _curriculum;
    var now = typeof nowMs === "number" && Number.isFinite(nowMs) ? nowMs : Date.now();
    if (!curr || !Array.isArray(curr.courses)) return [];

    var due = [];
    for (var c = 0; c < curr.courses.length; c++) {
      var course = curr.courses[c];
      var units = Array.isArray(course.units) ? course.units : [];
      for (var u = 0; u < units.length; u++) {
        var unit = units[u];
        var lessons = Array.isArray(unit.lessons) ? unit.lessons : [];
        for (var l = 0; l < lessons.length; l++) {
          var lesson = lessons[l];
          var stats = getLessonStats(log, lesson.id);
          if (stats.dueAt !== null && stats.dueAt <= now) {
            due.push({
              courseId: course.id,
              unitId: unit.id,
              lessonId: lesson.id,
              title: lesson.title,
              dueAt: stats.dueAt,
              srsStep: stats.srsStep,
              lastPct: stats.lastPct,
              bestPct: stats.bestPct
            });
          }
        }
      }
    }

    due.sort(function (a, b) {
      return a.dueAt - b.dueAt;
    });
    return due;
  }

  function getOverallLevel(curriculum, log) {
    var curr = curriculum || _curriculum;
    if (!curr || !Array.isArray(curr.courses)) {
      return {
        level: 1,
        completedLessons: 0,
        totalLessons: 0,
        pct: 0,
        currentUnitTitle: ""
      };
    }

    var totalLessons = 0;
    var completedLessons = 0;
    var currentUnitTitle = "";
    var lastUnitTitle = "";

    for (var c = 0; c < curr.courses.length; c++) {
      var units = Array.isArray(curr.courses[c].units) ? curr.courses[c].units : [];
      for (var u = 0; u < units.length; u++) {
        var unit = units[u];
        if (unit.title) lastUnitTitle = unit.title;
        var lessons = Array.isArray(unit.lessons) ? unit.lessons : [];
        var unitHasIncomplete = false;
        for (var l = 0; l < lessons.length; l++) {
          totalLessons += 1;
          if (getLessonStats(log, lessons[l].id).completed) {
            completedLessons += 1;
          } else {
            unitHasIncomplete = true;
          }
        }
        if (unitHasIncomplete && !currentUnitTitle && unit.title) {
          currentUnitTitle = unit.title;
        }
      }
    }

    if (!currentUnitTitle) currentUnitTitle = lastUnitTitle;
    var pct = totalLessons > 0 ? Math.round((completedLessons / totalLessons) * 100) : 0;

    return {
      level: 1 + completedLessons,
      completedLessons: completedLessons,
      totalLessons: totalLessons,
      pct: pct,
      currentUnitTitle: currentUnitTitle
    };
  }

  function getGuidebook(curriculum, lessonId) {
    var curr = curriculum || _curriculum;
    if (!curr || !Array.isArray(curr.courses) || typeof lessonId !== "string" || !lessonId) {
      return null;
    }

    for (var c = 0; c < curr.courses.length; c++) {
      var course = curr.courses[c];
      var units = Array.isArray(course.units) ? course.units : [];
      for (var u = 0; u < units.length; u++) {
        var unit = units[u];
        var lessons = Array.isArray(unit.lessons) ? unit.lessons : [];
        for (var l = 0; l < lessons.length; l++) {
          var lesson = lessons[l];
          if (!lesson || lesson.id !== lessonId) continue;

          var gb = lesson.guidebook;
          if (!gb || typeof gb !== "object" || Array.isArray(gb) || !Array.isArray(gb.bullets) || gb.bullets.length === 0) {
            return null;
          }
          var bullets = [];
          for (var i = 0; i < gb.bullets.length; i++) {
            if (typeof gb.bullets[i] !== "string" || gb.bullets[i].trim().length === 0) {
              return null;
            }
            bullets.push(gb.bullets[i]);
          }
          return {
            lessonId: lesson.id,
            title: lesson.title || "",
            courseId: course.id,
            unitId: unit.id,
            bullets: bullets,
            tip: typeof gb.tip === "string" ? gb.tip : ""
          };
        }
      }
    }

    return null;
  }

  return {
    SRS_INTERVALS: SRS_INTERVALS,
    init: init,
    normalizeLog: normalizeLog,
    recordAnswer: recordAnswer,
    recordLessonClose: recordLessonClose,
    getLessonStats: getLessonStats,
    isLessonUnlocked: isLessonUnlocked,
    getDueLessons: getDueLessons,
    getOverallLevel: getOverallLevel,
    getGuidebook: getGuidebook
  };
});
