// Cadran "Anneaux" pour Garmin vívoactive 6 (écran AMOLED rond 390 x 390)
// Affiche : batterie (% + jours restants), heure, 3 anneaux d'activité
// (calories actives, pas, minutes intensives) et la date.

import Toybox.ActivityMonitor;
import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.UserProfile;
import Toybox.WatchUi;

// Les réglages (objectifs, couleurs) se changent dans l'appli Connect IQ :
// voir resources/settings/. Valeurs par défaut dans properties.xml.

function reglage(cle as String, defaut as Number) as Number {
    var v = Application.Properties.getValue(cle);
    return (v instanceof Number) ? v : defaut;
}

// Version claire d'une couleur, pour le tour qui se superpose
function eclaircir(c as Number) as Number {
    var rr = (c >> 16) & 0xFF;
    var gg = (c >> 8) & 0xFF;
    var bb = c & 0xFF;
    rr = rr + (255 - rr) * 35 / 100;
    gg = gg + (255 - gg) * 35 / 100;
    bb = bb + (255 - bb) * 35 / 100;
    return (rr << 16) | (gg << 8) | bb;
}

// Version sombre d'une couleur, pour le fond des anneaux
function assombrir(c as Number) as Number {
    return ((((c >> 16) & 0xFF) / 4) << 16) | ((((c >> 8) & 0xFF) / 4) << 8) | ((c & 0xFF) / 4);
}

class AnneauxView extends WatchUi.WatchFace {

    private var _endormi as Boolean = false;

    function initialize() {
        WatchFace.initialize();
    }

    function onLayout(dc as Dc) as Void {
    }

    function onUpdate(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();

        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        if (dc has :setAntiAlias) {
            dc.setAntiAlias(true);
        }

        var t = Gregorian.info(Time.now(), Time.FORMAT_LONG);

        // Mode "toujours allumé" : affichage minimal pour l'écran AMOLED
        if (_endormi) {
            dessinerVeille(dc, w, h, t);
            return;
        }

        dessinerBatterie(dc, w, h);
        dessinerHeure(dc, w, h, t);
        dessinerActivite(dc, w, h);
        dessinerDate(dc, w, h, t);
    }

    // ---------- Batterie ----------
    private function dessinerBatterie(dc as Dc, w as Number, h as Number) as Void {
        var stats = System.getSystemStats();
        var pct = stats.battery;
        var txt = pct.format("%d") + "%";
        if ((stats has :batteryInDays) && stats.batteryInDays != null) {
            txt = txt + "   " + stats.batteryInDays.format("%d") + " j";
        }

        var police = Graphics.FONT_TINY;
        var y = (h * 0.12).toNumber();
        var largTxt = dc.getTextWidthInPixels(txt, police);
        var lIcone = 26;
        var hIcone = 14;
        var x0 = (w - (lIcone + 4 + 8 + largTxt)) / 2;

        // Icône de pile
        dc.setPenWidth(2);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawRoundedRectangle(x0, y - hIcone / 2, lIcone, hIcone, 3);
        dc.fillRectangle(x0 + lIcone, y - 3, 3, 6);
        var remplissage = ((lIcone - 6) * pct / 100.0).toNumber();
        dc.setColor(pct > 20 ? 0x3DDC84 : 0xFF3B30, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(x0 + 3, y - hIcone / 2 + 3, remplissage, hIcone - 6);

        dc.setColor(reglage("coulTexte", 0xFFFFFF), Graphics.COLOR_TRANSPARENT);
        dc.drawText(x0 + lIcone + 4 + 8, y, police, txt,
            Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // ---------- Heure HH:MM:SS ----------
    private function dessinerHeure(dc as Dc, w as Number, h as Number, t as Gregorian.Info) as Void {
        var txt = Lang.format("$1$:$2$:$3$", [
            (t.hour as Number).format("%02d"),
            (t.min as Number).format("%02d"),
            (t.sec as Number).format("%02d")
        ]);
        var police = Graphics.FONT_NUMBER_MEDIUM;
        if (dc.getTextWidthInPixels(txt, police) > w * 0.86) {
            police = Graphics.FONT_NUMBER_MILD;
        }
        dc.setColor(reglage("coulHeure", 0xFFFFFF), Graphics.COLOR_TRANSPARENT);
        dc.drawText(w / 2, (h * 0.27).toNumber(), police, txt,
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // ---------- Anneaux + valeurs ----------
    private function dessinerActivite(dc as Dc, w as Number, h as Number) as Void {
        var info = ActivityMonitor.getInfo();

        var pas = (info.steps != null) ? info.steps as Number : 0;
        var objPas = reglage("objPas", 0);
        if (objPas <= 0) {
            objPas = (info.stepGoal != null && info.stepGoal > 0) ? info.stepGoal as Number : 10000;
        }

        var minutes = 0;
        if (info.activeMinutesDay != null) {
            minutes = info.activeMinutesDay.total;
        }
        // Garmin fixe un objectif hebdomadaire : on le ramène à la journée
        var objMin = reglage("objMin", 0);
        if (objMin <= 0) {
            objMin = 21;
            if (info.activeMinutesWeekGoal != null && info.activeMinutesWeekGoal > 0) {
                objMin = (info.activeMinutesWeekGoal as Number) / 7;
            }
        }
        var objCal = reglage("objCal", 500);
        if (objCal <= 0) {
            objCal = 500;
        }
        var cCal = reglage("coulCal", 0xFF7A00);
        var cPas = reglage("coulPas", 0xB46CFF);
        var cMin = reglage("coulMin", 0x22D3EE);

        var cal = caloriesActives(info);

        var cx = (w * 0.34).toNumber();
        var cy = (h * 0.58).toNumber();
        var ep = (w * 0.036).toNumber();          // épaisseur d'un anneau
        var r1 = (w * 0.185).toNumber();
        var r2 = r1 - ep - 4;
        var r3 = r2 - ep - 4;

        dessinerAnneau(dc, cx, cy, r1, ep, (cal == null ? 0 : cal).toFloat() / objCal, cCal, assombrir(cCal));
        dessinerAnneau(dc, cx, cy, r2, ep, pas.toFloat() / objPas, cPas, assombrir(cPas));
        dessinerAnneau(dc, cx, cy, r3, ep, minutes.toFloat() / objMin, cMin, assombrir(cMin));

        // Valeurs à droite des anneaux
        var x = (w * 0.57).toNumber();
        var pasLigne = (r1 * 0.68).toNumber();
        var police = Graphics.FONT_NUMBER_MILD;
        var just = Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER;

        dc.setColor(cCal, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, cy - pasLigne, police, (cal == null) ? "--" : cal.toString(), just);
        dc.setColor(cPas, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, cy, police, pas.toString(), just);
        dc.setColor(cMin, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, cy + pasLigne, police, minutes.toString(), just);
    }

    private function dessinerAnneau(dc as Dc, x as Number, y as Number, r as Number, ep as Number,
                                    prog as Float, coul as Number, fond as Number) as Void {
        var rayonBout = ep / 2;
        // Fond de l'anneau
        dc.setPenWidth(ep);
        dc.setColor(fond, Graphics.COLOR_TRANSPARENT);
        dc.drawCircle(x, y, r);
        if (prog <= 0.0) {
            return;
        }

        if (prog < 1.0) {
            // Premier tour : arc + bouts arrondis
            var angle = 360.0 * prog;
            if (angle < 3.0) {
                angle = 3.0;
            }
            dc.setColor(coul, Graphics.COLOR_TRANSPARENT);
            dc.drawArc(x, y, r, Graphics.ARC_CLOCKWISE, 90, 90 - angle);
            boutRond(dc, x, y, r, 0.0, rayonBout, coul);
            boutRond(dc, x, y, r, angle, rayonBout, coul);
            return;
        }

        // Objectif atteint : anneau plein, puis le tour suivant se superpose
        dc.setColor(coul, Graphics.COLOR_TRANSPARENT);
        dc.drawCircle(x, y, r);
        var reste = prog - prog.toNumber();
        var angle2 = 360.0 * reste;
        if (angle2 < 12.0) {
            angle2 = 12.0;   // garde le bout visible pile à 100 %, 200 %...
        }
        var clair = eclaircir(coul);
        dc.setColor(clair, Graphics.COLOR_TRANSPARENT);
        dc.drawArc(x, y, r, Graphics.ARC_CLOCKWISE, 90, 90 - angle2);
        boutRond(dc, x, y, r, 0.0, rayonBout, clair);
        // Ombre sous le bout pour l'effet de superposition
        boutRond(dc, x, y, r, angle2 + 4.0, rayonBout + 1, 0x000000);
        boutRond(dc, x, y, r, angle2, rayonBout, clair);
    }

    // Disque au bout d'un arc ; angle en degrés depuis midi, sens horaire
    private function boutRond(dc as Dc, x as Number, y as Number, r as Number, angle as Float,
                              rayon as Number, coul as Number) as Void {
        var rad = angle * Math.PI / 180.0;
        var bx = x + r * Math.sin(rad);
        var by = y - r * Math.cos(rad);
        dc.setColor(coul, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(bx.toNumber(), by.toNumber(), rayon);
    }

    // Calories actives = calories totales - calories de repos écoulées depuis minuit
    private function caloriesActives(info as ActivityMonitor.Info) as Number? {
        var total = info.calories;
        if (total == null) {
            return null;
        }
        var t = Gregorian.info(Time.now(), Time.FORMAT_SHORT);
        var fraction = ((t.hour as Number) * 60 + (t.min as Number)) / 1440.0;
        // Calories de repos sur 24 h saisies dans les réglages (0 = calcul automatique)
        var repos = reglage("calRepos", 0);
        if (repos > 0) {
            var a = total - repos * fraction;
            return (a > 0) ? a.toNumber() : 0;
        }
        var p = UserProfile.getProfile();
        if (p.weight == null || p.height == null || p.birthYear == null) {
            return total;
        }
        var age = (t.year as Number) - (p.birthYear as Number);
        // Métabolisme de repos sur 24 h, formule qui colle aux chiffres de Garmin
        var bmr = -6.116 * age + 7.628 * (p.height as Number) + 12.2 * ((p.weight as Numeric) / 1000.0);
        bmr += (p.gender == UserProfile.GENDER_MALE) ? 5.2 : -197.6;
        var actif = total - bmr * fraction;
        return (actif > 0) ? actif.toNumber() : 0;
    }

    // ---------- Date dans une pastille ----------
    private function dessinerDate(dc as Dc, w as Number, h as Number, t as Gregorian.Info) as Void {
        var txt = ((t.day_of_week as String) + " " + (t.day as Number).toString() + " " + (t.month as String)).toUpper();
        var police = Graphics.FONT_TINY;
        if (dc.getTextWidthInPixels(txt, police) > w * 0.62) {
            police = Graphics.FONT_XTINY;
        }
        var lt = dc.getTextWidthInPixels(txt, police);
        var ht = dc.getFontHeight(police);
        var y = (h * 0.85).toNumber();
        var marge = 14;

        dc.setColor(0x262626, Graphics.COLOR_TRANSPARENT);
        dc.fillRoundedRectangle((w - lt) / 2 - marge, y - ht / 2 - 4, lt + 2 * marge, ht + 8, (ht + 8) / 2);
        dc.setColor(reglage("coulTexte", 0xFFFFFF), Graphics.COLOR_TRANSPARENT);
        dc.drawText(w / 2, y, police, txt, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // ---------- Mode veille (always-on) ----------
    private function dessinerVeille(dc as Dc, w as Number, h as Number, t as Gregorian.Info) as Void {
        var txt = (t.hour as Number).format("%02d") + ":" + (t.min as Number).format("%02d");
        // Léger décalage chaque minute pour protéger l'écran AMOLED
        var dec = ((t.min as Number) % 5 - 2) * 3;
        dc.setColor(0x808080, Graphics.COLOR_TRANSPARENT);
        dc.drawText(w / 2 + dec, h / 2 + dec, Graphics.FONT_NUMBER_MEDIUM, txt,
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    function onEnterSleep() as Void {
        _endormi = true;
        WatchUi.requestUpdate();
    }

    function onExitSleep() as Void {
        _endormi = false;
        WatchUi.requestUpdate();
    }
}
