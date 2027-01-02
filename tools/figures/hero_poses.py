"""The heroes' stances and blows, placed by points measured on the original's sprites (pose.M: pixels right of and above the
cell's middle, seen from the front and from the left). A mace shares the sword tables except for the Warrior’s dungeon walk."""
import numpy as np

from pose import M, breathe, fall, hit, put, table, walk

NEED = ['STAND', 'WALK', 'ATTACK', 'GOTHIT', 'DEATH', 'SPELL', 'BLOCK']


def to(a, b):
    """The direction from a to b."""
    d = np.array(b) - np.array(a)
    return tuple(np.round(d / np.linalg.norm(d), 3).tolist())


def pole(low, high, r, l, flip=False):
    """Both fists on a long shaft from `low` to `high`, at the fractions r and l of its length."""
    a, b = np.array(low), np.array(high)
    d = to(low, high)
    return dict(rg=tuple(a + (b - a) * r), rhd=d if not flip else tuple(-x for x in d), lg=tuple(a + (b - a) * l), lhd=d)


UP, FRONT = (0, 1, 0), (0, 0, -1)


def bow_low(at, d, up):
    return dict(lg=at, lhd=tuple(d) + tuple(up), lhp=(-.6, -.6, .6))


def draw(at, tilt=(0, 1, 0)):
    """The left arm stretched to the target with the bow upright in the fist."""
    return dict(lg=at, lhd=tuple(tilt) + (0, 0, 1), lhp=(-.2, -1, .1))


def warrior():
    S = dict(at=(.04, .735, 0), hips=(-66, -5, 0), spine=(-6, -6, 0), chest=(-6, -4, 0), neck=(10, -4, 0), head=(40, 0, 0), rg=(.28, .82, .02), lg=(.30, .76, -.38),
             rhp=(.1, -.8, 1), lhp=(-.3, -1, -.1), lf=(.06, .085, -.31), lfr=(-32, 0, 0), lfp=(.45, 0, -1), rf=(.04, .085, .30), rfr=(-74, 0, 0), rfp=(1, 0, -.35))
    W = put(S, at=(.05, .69, .05), hips=(-74, -4, -4), spine=(-8, 0, -4), chest=(-10, 0, -4), head=(52, 0, 0), lf=(-.02, .085, -.40), rf=(.06, .085, .28))
    H = put(S, at=(.12, .66, -.10), hips=(-34, -16, 0), spine=(4, -10, 0), chest=(10, -10, 0), neck=(4, 4, 0), head=(14, 14, 0), lf=(-.02, .085, -.44), lfr=(-8, 0, 0), lfp=(0, 0, -1), rf=(.36, .10, .32),
            rfr=(-50, -14, 0), rfp=(.6, 0, -1))
    A = put(H, at=(.10, .66, -.12), hips=(-14, -14, 0), chest=(22, -12, 0), head=(0, 12, 0))
    up = (.45, .38, .06)
    sword = [put(S, rg=(.38, .90, .36), rhd=up, rhp=(.4, -1, .4)), put(W, rg=(.14, 1.10, .60), rhd=(-.02, 1, .15), rhp=(.5, -.6, 1), lg=(.42, .92, -.24)),
             put(H, rg=(.50, 1.12, -.58), rhd=(.49, .32, -.30), rhp=(.8, -.8, .3), lg=(-.32, .82, -.02), lhp=(-.8, -.2, .6)),
             put(A, rg=(-.12, .80, -.58), rhd=(-.62, -.25, -.45), rhp=(.8, .2, .4), lg=(-.38, .86, .14), lhp=(-.8, .2, .8))]
    shield = dict(lg=(.24, .82, -.36), sd=(.0, .04, -1, 0, 1, 0), lhp=(-.8, -.6, .2))
    sword_shield = [put(sword[0], **shield), put(sword[1], lg=(.22, 1.02, -.26), sd=(.05, .05, -1, 0, 1, 0), lhp=(-.8, -.6, .2)),
                    put(sword[2], lg=(-.26, .92, -.30), sd=(-1, .05, -.2, 0, 1, 0), lhp=(-.8, -.6, .5)), put(sword[3], lg=(-.34, .92, -.10), sd=(-1, .05, -.1, 0, 1, 0), lhp=(-.8, -.6, .5))]
    fists = [put(S, rg=(.27, .86, -.02)), put(W, rg=(.28, .86, .34), rhp=(.4, -.5, 1), lg=(.42, .98, -.30)), put(H, rg=(.40, 1.06, -.58), rhp=(.8, -.4, .3), lg=(-.10, .92, -.26), lhp=(-.8, -.4, .6)),
             put(A, rg=(-.02, 1.0, -.58), rhp=(.9, .2, .2), lg=(-.22, .92, -.10), lhp=(-.8, -.4, .6))]
    bash = [put(fists[0], **shield), put(W, hips=(-104, -4, 0), chest=(-20, -4, 0), head=(80, 0, 0), rg=(-.12, .92, .24), rhp=(-.4, -.4, 1), lg=(.42, .98, .16), sd=(.4, 0, 1, 0, 1, 0), lhp=(.2, -.8, -.4)),
            put(A, hips=(10, -16, 0), rg=(.44, .86, .10), rhp=(.6, -.4, 1), lg=(-.28, 1.08, -.50), sd=(-1, .1, -.5, 0, 1, 0), lhp=(-.8, -.6, .4)),
            put(A, hips=(16, -14, 0), rg=(.44, .84, .12), rhp=(.6, -.4, 1), lg=(-.40, 1.04, -.34), sd=(-1, .1, -.2, 0, 1, 0), lhp=(-.8, -.6, .4))]
    D = put(S, hips=(-74, 0, 0), spine=(-6, 0, 0), chest=(-6, 0, 0), neck=(20, 0, 0), head=(56, 0, 0), at=(.06, .74, .03))
    # bow carried: the right fist hangs by the body, not held out back like an empty sword grip
    bow = [put(S, rg=(.25, .84, .0), **bow_low((.06, .74, -.40), (1, .10, -.12), (.1, .9, .4))), put(D, rg=(.24, 1.34, .10), rhp=(.4, .2, 1), **draw((.22, 1.06, -.62))),
           put(D, rg=(.24, 1.13, .20), rhp=(.3, .1, 1), **draw((.22, 1.12, -.66))), put(D, rg=(.30, 1.20, .30), rhp=(.3, .1, 1), **draw((.22, 1.12, -.66)))]
    chop = put(S, at=(.10, .62, -.16), hips=(-40, -30, 0), spine=(0, -16, 0), chest=(4, -14, 0), neck=(0, 10, 0), head=(16, 24, 0), lf=(-.02, .085, -.44), lfr=(-14, 0, 0), lfp=(.1, 0, -1), rf=(.22, .10, .34), rfr=(-60, -10, 0))
    axe = [put(S, rhp=(.6, -.6, .8), **pole((.38, .72, -.50), (.42, 1.02, .50), .66, .20)), put(W, chest=(-10, 10, 0), rhp=(.8, .4, .4), lhp=(-.6, .6, -.6), **pole((.32, 1.62, -.22), (.30, 1.04, .74), .46, .12)),
           put(chop, rhp=(.8, .2, .3), lhp=(-.8, .2, .3), **pole((.06, .88, -.10), (.24, .42, -1.10), .52, .16)), put(chop, rhp=(.8, .2, .3), lhp=(-.8, .2, .3), **pole((.02, .74, -.12), (.10, .22, -1.06), .52, .16))]
    staff = [put(S, rhp=(.3, -.8, .6), lhp=(-.3, -1, .1), **pole((.21, .65, -.79), (.68, 1.06, .69), .60, .27)), put(W, rhp=(.5, -.7, .7), lhp=(-.3, -.8, -.4), **pole((.42, 1.04, -.80), (.42, 1.02, .80), .66, .32)),
             put(A, at=(.06, .69, -.04), hips=(-20, -6, 0), rhp=(.7, -.3, .8), lhp=(-.9, .1, .3), **pole((.25, .56, .50), (-.51, 1.40, -.90), .36, .68)),
             put(A, at=(.06, .69, -.04), hips=(-10, -6, 0), rhp=(.7, -.3, .8), lhp=(-.9, .1, .3), **pole((.35, .66, .46), (-.75, 1.10, -.80), .36, .68))]
    walk_ = dict(at=(.02, .77, 0), hips=(-18, -4, 0), spine=(-2, -3, 0), chest=(-2, -3, 0), neck=(2, 2, 0), head=(10, 4, 0), lf=(-.10, .085, 0), rf=(.10, .085, 0), lfp=(-.1, 0, -1), rfp=(.1, 0, -1))
    cast = dict(put(walk_, lf=(-.12, .085, -.14), rf=(.12, .085, .08), lfr=(10, 0, 0), rfr=(-24, 0, 0)), rg=(.24, 1.12, -.42), rhd=(0, 1, -.05), rhp=(.8, -.8, .2), lg=(-.30, .98, -.30), sd=(-.3, 0, -1, 0, 1, 0), lhp=(-.8, -.6, .4))
    # his own gait (the Barbarian shares it): shorter steps, lower foot lift, a heavier bob and shoulder roll under the plate
    gait = dict(stride=.50, lift=.068, bob=.034, sway=.012, lean=3, twist=6)
    return dict(k=1.0, stances=dict(unarmed=fists, unarmed_shield=bash, sword=sword, sword_shield=sword_shield, bow=bow, axe=axe, staff=staff), walk=walk_, cast=cast, gait=gait, die='back',
                town=dict(walk_, at=(0, .785, 0), hips=(0, 0, 0), spine=(0, -2, 0), chest=(0, -2, 0), head=(0, 0, 0), rg=(.31, .72, -.05), lg=(-.31, .72, -.05), rhp=(.5, 0, 1), lhp=(-.5, 0, 1),
                          lf=(-.10, .085, -.05), rf=(.12, .085, .04), lfr=(12, 0, 0), rfr=(-18, 0, 0)))


def rogue():
    S = dict(at=(.03, .815, 0), hips=(-28, 0, 3), spine=(0, 0, -3), chest=(4, 2, -2), neck=(4, 0, 0), head=(16, -2, 0), rg=(.24, .70, -.04), lg=(-.18, .74, -.20), rhp=(.5, 0, 1), lhp=(-.7, 0, .8),
             lf=(-.07, .085, -.18), lfr=(4, 0, 0), lfp=(-.1, 0, -1), rf=(.12, .085, .16), rfr=(-44, 0, 0), rfp=(.5, 0, -1))
    W = put(S, at=(.03, .74, .0), hips=(-40, 0, 0), chest=(-10, 6, 0), head=(44, -4, 0), lf=(-.08, .085, -.42), lfr=(0, 0, 0), rf=(.24, .10, .20), rfr=(-50, -14, 0))
    H = put(S, at=(.04, .69, -.12), hips=(16, -14, 0), spine=(8, -10, 0), chest=(14, -10, 0), neck=(-4, 6, 0), head=(-24, 14, 0), lf=(-.08, .085, -.45), rf=(.22, .11, .20), rfr=(-20, -20, 0))
    low = (.55, -.52, .10)
    sword = [put(S, rg=(.24, .74, -.04), rhd=low), put(W, rg=(.52, 1.26, .10), rhd=(-.02, 1, .02), rhp=(.4, -1, .4), lg=(-.02, .96, -.32), lhp=(-.8, -.6, .2)),
             put(H, rg=(-.24, .72, -.42), rhd=(-.40, -.66, -.62), rhp=(.9, .3, .1), lg=(-.36, 1.02, .16), lhp=(-.8, .3, .6)),
             put(H, hips=(26, -14, 0), rg=(-.36, .74, -.28), rhd=(-.8, -.35, -.1), rhp=(.9, .3, .1), lg=(-.38, .98, .20), lhp=(-.8, .3, .6))]
    sh = dict(lg=(-.12, .90, -.26), sd=(-.45, .05, -1, 0, 1, 0), lhp=(-.9, -.4, .4))
    sword_shield = [put(sword[0], **sh), put(sword[1], lg=(-.02, .95, -.32), sd=(0, .05, -1, 0, 1, 0), lhp=(-.9, -.4, .2)), put(sword[2], lg=(-.32, 1.00, .10), sd=(-1, .1, .3, 0, 1, 0), lhp=(-.8, .0, .8)),
                    put(sword[3], lg=(-.34, .98, .12), sd=(-1, .1, .3, 0, 1, 0), lhp=(-.8, .0, .8))]
    crouch = put(S, at=(-.06, .62, .06), hips=(30, -10, 0), chest=(10, -10, 0), head=(-30, 6, 0), rf=(.16, .44, -.20), rfr=(0, -20, 0), lf=(-.06, .085, .02), rg=(.14, .82, -.24), lg=(-.30, .84, -.04))
    kick = put(S, at=(-.02, .80, .12), hips=(58, 4, 34), spine=(0, 0, 14), chest=(0, 0, 12), neck=(0, 0, -20), head=(-50, 0, -10), rf=(-.16, 1.14, -.62), rfr=(40, 30, 40), rfp=(0, 1, 0), lf=(-.05, .085, .06), lfr=(40, 0, 0),
               lfp=(-.6, 0, -1), rg=(.20, .92, -.12), lg=(-.18, .80, .46), rhp=(.4, -.4, 1), lhp=(-.2, -1, .4))
    fists = [S, crouch, kick, put(crouch, at=(0, .70, .02), rf=(.10, .40, -.30))]
    bash = [put(S, **sh), put(W, rg=(.34, .92, .20), rhp=(.5, -.2, 1), lg=(-.10, .94, -.10), sd=(-.3, 0, -1, 0, 1, 0), lhp=(-.8, -.4, .8)),
            put(H, hips=(-10, -10, 0), rg=(.38, .84, .16), rhp=(.5, -.2, 1), lg=(-.10, 1.04, -.58), sd=(-.2, .1, -1, 0, 1, 0), lhp=(-.8, -.6, .4)),
            put(H, hips=(-4, -8, 0), rg=(.38, .84, .16), rhp=(.5, -.2, 1), lg=(-.22, 1.02, -.48), sd=(-.6, .1, -1, 0, 1, 0), lhp=(-.8, -.6, .4))]
    D = put(S, at=(.03, .79, .02), hips=(-62, 0, 0), spine=(-6, 0, 0), chest=(-8, 0, 0), neck=(14, 0, 0), head=(56, 0, 0), lf=(-.04, .085, -.24), rf=(.10, .085, .26), rfr=(-70, 0, 0))
    bow = [put(S, at=(.03, .80, .01), hips=(-44, 0, 0), head=(30, 0, 0), rg=(.24, .74, .08), **bow_low((-.18, .88, -.42), (.1, .9, -.4), (-.34, .2, .94))), put(D, rg=(.22, 1.08, .16), rhp=(.3, .1, 1), **draw((.18, 1.05, -.58))),
           put(D, rg=(.20, 1.10, .24), rhp=(.3, .1, 1), **draw((.18, 1.07, -.60))), put(D, rg=(.26, 1.18, .30), rhp=(.3, .1, 1), **draw((.18, 1.07, -.60)))]
    axe = [put(S, rhp=(.7, -.3, .7), lhp=(-.8, -.2, .7), **pole((-.24, .62, .02), (.48, .90, -.24), .62, .22)), put(W, chest=(-4, 12, 0), rhp=(.9, .2, .2), lhp=(-.7, .3, -.4), **pole((.38, 1.36, -.10), (-.22, 1.58, .38), .52, .14)),
           put(H, at=(.02, .68, -.12), hips=(0, -20, 0), rhp=(.9, .2, .2), lhp=(-.8, .2, .4), **pole((.14, .72, -.10), (-.28, .80, -.98), .54, .16)), put(H, at=(.02, .67, -.12), hips=(8, -22, 0), rhp=(.9, .2, .2), lhp=(-.8, .2, .4), **pole((.12, .70, -.14), (-.52, .52, -.80), .54, .16))]
    staff = [put(S, hips=(-34, 0, 0), rhp=(.6, -.6, .8), lhp=(-.6, -.8, .2), **pole((.22, .80, -.80), (.26, .78, .62), .66, .34)), put(W, rhp=(.7, -.2, .8), lhp=(-.6, -.3, -.6), **pole((-.10, .70, .80), (.60, 1.38, -.22), .38, .74)),
             put(H, at=(.02, .72, -.06), hips=(-10, -4, 0), rhp=(.8, -.3, .6), lhp=(-.9, 0, .2), **pole((.10, .62, .16), (-.36, 1.36, -1.02), .28, .60)), put(H, at=(.02, .72, -.06), hips=(0, -4, 0), rhp=(.8, -.3, .6), lhp=(-.9, 0, .2), **pole((.24, .70, .16), (-.62, 1.10, -.92), .28, .60))]
    walk_ = dict(at=(.0, .815, 0), hips=(-8, -4, 0), spine=(0, -2, 0), chest=(0, 0, 0), neck=(0, 2, 0), head=(8, 2, 0), lf=(-.07, .085, 0), rf=(.07, .085, 0), lfp=(-.1, 0, -1), rfp=(.1, 0, -1))
    cast = dict(put(walk_, lf=(-.08, .085, -.14), rf=(.11, .085, .10), rfr=(-24, 0, 0)), rg=(.12, 1.12, -.44), rhd=(0, 1, -.04), rhp=(.8, -.8, .2), lg=(-.20, .94, -.22), sd=(-.4, 0, -1, 0, 1, 0), lhp=(-.9, -.4, .4))
    return dict(k=1.0, stances=dict(unarmed=fists, unarmed_shield=bash, sword=sword, sword_shield=sword_shield, bow=bow, axe=axe, staff=staff), walk=walk_, cast=cast, die='back',
                town=dict(walk_, hips=(0, 0, 0), head=(0, 0, 0), rg=(.25, .72, -.03), lg=(-.25, .72, -.03), rhp=(.5, 0, 1), lhp=(-.5, 0, 1), lf=(-.08, .085, -.05), rf=(.08, .085, .03), lfr=(10, 0, 0), rfr=(-14, 0, 0)))


def sorcerer():
    S = dict(at=(.0, .80, .04), hips=(-10, -2, 0), spine=(0, -2, 0), chest=(0, -4, 0), neck=(0, -4, 0), head=(6, 0, 0), rg=(.30, .70, -.10), lg=(-.16, .78, -.34), rhp=(.6, .1, 1), lhp=(-.8, -.2, .6),
             lf=(-.08, .085, -.24), lfr=(6, 0, 0), lfp=(-.1, 0, -1), rf=(.13, .085, .04), rfr=(-20, 0, 0), rfp=(.3, 0, -1))
    W = put(S, at=(.06, .74, -.06), hips=(-34, 0, 0), chest=(-12, 6, 0), head=(34, 0, 0), lf=(-.04, .085, -.44), rf=(.24, .10, .14), rfr=(-46, -14, 0))
    H = put(S, at=(.04, .72, -.18), hips=(14, -16, 0), spine=(8, -10, 0), chest=(12, -10, 0), neck=(-4, 4, 0), head=(-20, 18, 0), lf=(-.04, .085, -.52), rf=(.18, .11, .10), rfr=(-20, -22, 0))
    sword = [put(S, rg=(.42, .72, -.10), rhd=(.62, -.18, -.62)), put(W, rg=(.50, 1.32, .06), rhd=(-.22, .90, .26), rhp=(.6, -.8, .3), lg=(-.02, .98, -.46), lhp=(-.8, -.6, .2)),
             put(H, rg=(-.16, .78, -.56), rhd=(-.24, -.60, -.70), rhp=(.9, .3, .1), lg=(-.36, 1.14, .08), lhp=(-.8, .3, .6)), put(H, hips=(26, -14, 0), rg=(-.32, .76, -.40), rhd=(-.75, -.45, -.25), rhp=(.9, .3, .1), lg=(-.38, 1.06, .16), lhp=(-.8, .3, .6))]
    sh = dict(lg=(-.12, .84, -.38), sd=(-.9, .05, -.5, 0, 1, 0), lhp=(-.9, -.3, .5))
    sword_shield = [put(sword[0], **sh), put(sword[1], lg=(.06, 1.0, -.46), sd=(0, .1, -1, 0, 1, 0), lhp=(-.9, -.4, .2)), put(sword[2], lg=(-.36, 1.12, .06), sd=(-.7, .3, .6, 0, 1, 0), lhp=(-.8, .0, .8)),
                    put(sword[3], lg=(-.36, 1.06, .10), sd=(-.7, .3, .6, 0, 1, 0), lhp=(-.8, .0, .8))]
    fists = [S, put(W, rg=(.38, 1.30, -.06), rhp=(.7, -.6, .5), lg=(.30, 1.02, -.44), lhp=(-.5, -.8, .1)), put(H, hips=(-6, -12, 0), rg=(.10, 1.02, -.68), rhp=(.8, -.6, .3), lg=(-.10, 1.00, -.66), lhp=(-.8, -.6, .3)),
             put(H, hips=(-6, -10, 0), rg=(.14, .98, -.62), rhp=(.8, -.6, .3), lg=(-.14, .98, -.62), lhp=(-.8, -.6, .3))]
    bash = [put(S, **sh), put(W, rg=(.36, .92, .10), rhp=(.5, -.2, 1), lg=(-.06, .98, -.30), sd=(-.2, 0, -1, 0, 1, 0), lhp=(-.8, -.4, .8)), put(H, hips=(-8, -12, 0), rg=(.40, .86, .02), rhp=(.5, -.2, 1), lg=(-.08, 1.08, -.68), sd=(-.1, .1, -1, 0, 1, 0), lhp=(-.8, -.6, .4)),
            put(H, hips=(-4, -10, 0), rg=(.40, .86, .02), rhp=(.5, -.2, 1), lg=(-.18, 1.04, -.58), sd=(-.4, .1, -1, 0, 1, 0), lhp=(-.8, -.6, .4))]
    D = put(S, at=(.05, .77, .0), hips=(-62, 0, 0), spine=(-6, 0, 0), chest=(-8, 0, 0), neck=(14, 0, 0), head=(58, 0, 0), lf=(-.02, .085, -.30), rf=(.10, .085, .22), rfr=(-66, 0, 0))
    bow = [put(S, rg=(.34, .74, -.02), **bow_low((.02, .82, -.38), (.86, .39, -.19), (-.2, .9, .35))), put(D, at=(.05, .78, .0), rg=(.28, 1.02, -.20), rhp=(.4, -.3, 1), **draw((.22, 1.06, -.62), (.1, 1, -.2))),
           put(D, rg=(.22, 1.14, .22), rhp=(.3, .1, 1), **draw((.22, 1.12, -.66))), put(D, rg=(.28, 1.22, .28), rhp=(.3, .1, 1), **draw((.22, 1.12, -.66)))]
    axe = [put(S, rhp=(.8, -.2, .6), lhp=(-.8, -.2, .6), **pole((-.22, .70, -.40), (.62, 1.04, -.22), .66, .22)), put(W, rhp=(.8, .1, .5), lhp=(-.8, .1, .3), **pole((.20, 1.02, -.70), (.70, 1.66, -.40), .52, .16)),
           put(H, at=(.02, .70, -.20), hips=(0, -32, 0), spine=(0, -16, 0), rhp=(.9, .2, .2), lhp=(-.9, .2, .2), **pole((-.02, .82, -.28), (0, .44, -1.10), .54, .18)), put(H, at=(.02, .69, -.20), hips=(4, -34, 0), spine=(0, -16, 0), rhp=(.9, .2, .2), lhp=(-.9, .2, .2), **pole((-.02, .74, -.30), (-.06, .22, -1.04), .54, .18))]
    staff = [put(S, rhp=(.7, -.3, .8), lhp=(-.8, -.4, .4), **pole((.51, .60, .21), (-.54, 1.20, -.82), .33, .62)), put(W, rhp=(.7, -.2, .8), lhp=(-.6, -.3, -.6), **pole((.32, .87, .62), (.42, 1.34, -.73), .40, .72)),
             put(H, at=(.02, .74, -.12), hips=(-6, -6, 0), rhp=(.8, -.3, .6), lhp=(-.9, .3, .2), **pole((.06, .60, .30), (-.49, 1.46, -.95), .34, .66)), put(H, at=(.02, .74, -.12), hips=(4, -6, 0), rhp=(.8, -.3, .6), lhp=(-.9, .3, .2), **pole((.24, .70, .22), (-.74, 1.16, -.86), .34, .66))]
    walk_ = dict(at=(.0, .815, 0), hips=(-6, -4, 0), spine=(0, -3, 0), chest=(0, -2, 0), neck=(0, 0, 0), head=(6, 4, 0), lf=(-.08, .085, 0), rf=(.08, .085, 0), lfp=(-.1, 0, -1), rfp=(.1, 0, -1))
    cast = dict(put(walk_, at=(0, .80, 0), chest=(0, 6, 0), head=(0, 8, 0), lf=(-.08, .085, -.18), rf=(.11, .085, .10), rfr=(-24, 0, 0)), rg=(.10, 1.60, -.20), rhd=(0, 1, .25), rhp=(1, -.2, -.2), lg=(-.10, 1.52, -.26), sd=(0, .3, -1, 0, 1, 0), lhp=(-1, -.2, -.2))
    return dict(k=1.0, stances=dict(unarmed=fists, unarmed_shield=bash, sword=sword, sword_shield=sword_shield, bow=bow, axe=axe, staff=staff), walk=walk_, cast=cast, die='face',
                town=dict(walk_, hips=(0, 0, 0), head=(0, 0, 0), rg=(.28, .74, -.05), lg=(-.28, .74, -.05), rhp=(.5, 0, 1), lhp=(-.5, 0, 1), lf=(-.08, .085, -.05), rf=(.09, .085, .03), lfr=(10, 0, 0), rfr=(-14, 0, 0)))


def monk():
    S = dict(at=(.02, .79, .02), hips=(-26, 0, 0), spine=(0, -2, 0), chest=(2, 0, 0), neck=(4, 0, 0), head=(18, 0, 0), rg=(.20, .94, -.24), lg=(-.02, .92, -.42), rhp=(.8, -.6, .4), lhp=(-.8, -.6, .3),
             lf=(-.09, .085, -.22), lfr=(4, 0, 0), lfp=(-.1, 0, -1), rf=(.17, .085, .06), rfr=(-40, 0, 0), rfp=(.5, 0, -1))
    W = put(S, at=(.02, .76, .0), hips=(-34, 0, 0), chest=(-8, 4, 0), head=(38, 0, 0), lf=(-.12, .085, -.34), rf=(.20, .09, .10), rfr=(-48, -10, 0))
    H = put(S, at=(-.04, .73, -.08), hips=(30, -10, 0), spine=(10, -6, 0), chest=(14, -4, 0), neck=(-4, 0, 0), head=(-34, 10, 0), rf=(.10, .085, -.34), rfr=(10, 0, 0), rfp=(.2, 0, -1), lf=(-.24, .10, .16), lfr=(30, -16, 0), lfp=(-.4, 0, -1))
    sword = [put(S, rg=(.34, 1.04, .08), rhd=(-.70, .45, -.28), rhp=(.7, -.6, .4), lg=(-.10, 1.0, -.44)), put(W, rg=(.34, 1.42, -.04), rhd=(-.88, .12, .30), rhp=(.9, -.3, .3), lg=(-.04, 1.0, -.40)),
             put(H, rg=(-.36, .74, -.30), rhd=(-.58, -.38, -.66), rhp=(.8, .3, -.2), lg=(-.34, 1.0, .16), lhp=(-.8, .2, .8)), put(H, hips=(40, -10, 0), rg=(-.42, .76, -.16), rhd=(-.9, -.2, -.1), rhp=(.8, .3, -.2), lg=(-.36, 1.0, .20), lhp=(-.8, .2, .8))]
    sh = dict(lg=(-.18, 1.04, -.46), sd=(-1, .05, -.5, 0, 1, 0), lhp=(-.8, -.6, .4))
    sword_shield = [put(sword[0], **sh), put(sword[1], lg=(.0, 1.02, -.42), sd=(0, .05, -1, 0, 1, 0), lhp=(-.8, -.6, .3)), put(sword[2], lg=(-.32, 1.0, .12), sd=(-.7, .1, .6, 0, 1, 0), lhp=(-.8, .2, .8)),
                    put(sword[3], lg=(-.34, 1.0, .14), sd=(-.7, .1, .6, 0, 1, 0), lhp=(-.8, .2, .8))]
    coil = put(S, at=(.04, .74, .10), hips=(-60, 0, 0), chest=(-10, 0, 0), head=(60, 0, 0), rg=(.26, 1.08, -.16), lg=(.18, 1.02, -.42), lf=(-.10, .085, -.36), rf=(.14, .085, .10), rfr=(-60, 0, 0))
    kick = put(S, at=(.14, .56, .10), hips=(-70, 0, -16), spine=(0, 0, -8), chest=(0, 0, -6), neck=(10, 0, 10), head=(60, 0, 8), lf=(.24, .42, -.62), lfr=(-60, 10, 0), lfp=(.3, 1, -.2), rf=(.10, .085, .18), rfr=(-70, 0, 0), rfp=(1, 0, -.4),
               rg=(.38, .98, -.04), lg=(.34, 1.06, -.26), rhp=(.6, -.8, .4), lhp=(-.2, -1, -.2))
    fists = [S, coil, kick, put(coil, at=(.08, .66, .06), lf=(.06, .24, -.44))]
    bash = [put(S, **sh), put(W, rg=(.26, 1.0, .06), rhp=(.5, -.4, 1), lg=(-.06, 1.02, -.28), sd=(-.2, 0, -1, 0, 1, 0), lhp=(-.8, -.4, .8)), put(W, at=(.0, .74, -.10), hips=(-6, -10, 0), chest=(4, -8, 0), head=(4, 8, 0), rg=(.34, .92, .06), rhp=(.5, -.2, 1), lg=(-.10, 1.08, -.64),
                 sd=(-.1, .1, -1, 0, 1, 0), lhp=(-.8, -.6, .4)), put(W, at=(.0, .75, -.08), hips=(-4, -8, 0), head=(4, 4, 0), rg=(.34, .92, .06), rhp=(.5, -.2, 1), lg=(-.20, 1.04, -.54), sd=(-.4, .1, -1, 0, 1, 0), lhp=(-.8, -.6, .4))]
    D = put(S, at=(.03, .78, .02), hips=(-60, 0, 0), spine=(-6, 0, 0), chest=(-8, 0, 0), neck=(14, 0, 0), head=(56, 0, 0), lf=(-.06, .085, -.22), rf=(.12, .085, .20), rfr=(-70, 0, 0))
    bow = [put(S, rg=(.20, .96, -.06), **bow_low((.08, .94, -.48), (.90, .62, .0), (-.4, .8, .35))), put(D, rg=(.22, 1.08, -.20), rhp=(.4, -.2, 1), **draw((.18, 1.10, -.58))), put(D, rg=(.22, 1.12, .22), rhp=(.3, .1, 1), **draw((.18, 1.12, -.62))),
           put(D, rg=(.28, 1.20, .28), rhp=(.3, .1, 1), **draw((.18, 1.12, -.62)))]
    axe = [put(S, rhp=(.8, -.5, .4), lhp=(-.8, -.4, .3), **pole((-.06, .70, -.58), (.36, 1.38, -.02), .62, .28)), put(W, chest=(-6, 10, 0), rhp=(.9, .1, .3), lhp=(-.7, .3, -.4), **pole((.28, 1.20, -.60), (.46, 1.46, .32), .60, .22)),
           put(H, at=(.0, .68, -.16), hips=(0, -34, 0), spine=(0, -14, 0), chest=(0, -10, 0), head=(0, 26, 0), lf=(-.10, .085, -.42), lfr=(0, 0, 0), rf=(.20, .11, .16), rfr=(-30, -16, 0), rhp=(.9, .2, .2), lhp=(-.9, .2, .2), **pole((-.14, .60, -.36), (.10, .84, -1.10), .50, .16)),
           put(H, at=(.0, .67, -.16), hips=(4, -36, 0), spine=(0, -14, 0), chest=(0, -10, 0), head=(0, 26, 0), lf=(-.10, .085, -.42), lfr=(0, 0, 0), rf=(.20, .11, .16), rfr=(-30, -16, 0), rhp=(.9, .2, .2), lhp=(-.9, .2, .2), **pole((-.10, .72, -.30), (-.12, .20, -1.02), .50, .16))]
    staff = [put(S, rhp=(.8, -.5, .5), lhp=(-.8, -.5, .2), **pole((-.18, .76, -.90), (.66, 1.20, .30), .64, .34)), put(W, rhp=(.6, -.4, .8), lhp=(-.6, -.6, -.4), **pole((.15, 1.12, .78), (.41, 1.0, -.72), .36, .68)),
             put(H, at=(.0, .62, -.10), hips=(-10, -18, 0), chest=(-4, -8, 0), head=(8, 16, 0), lf=(-.12, .085, -.50), lfr=(4, 0, 0), rf=(.22, .11, .14), rfr=(-36, -16, 0), rhp=(.8, -.2, .5), lhp=(-.9, .1, .2), **pole((.53, .42, -.34), (-.72, 1.22, -.92), .33, .62)),
             put(H, at=(.0, .64, -.10), hips=(0, -16, 0), chest=(4, -8, 0), head=(0, 14, 0), lf=(-.12, .085, -.50), lfr=(4, 0, 0), rf=(.22, .11, .14), rfr=(-36, -16, 0), rhp=(.8, -.2, .5), lhp=(-.9, .1, .2), **pole((.40, .60, -.60), (-.90, 1.0, -.40), .33, .62))]
    walk_ = dict(at=(.0, .80, 0), hips=(-10, -4, 0), spine=(0, -2, 0), chest=(0, -2, 0), neck=(0, 0, 0), head=(10, 4, 0), lf=(-.10, .085, 0), rf=(.10, .085, 0), lfp=(-.1, 0, -1), rfp=(.1, 0, -1))
    cast = dict(put(walk_, lf=(-.14, .085, -.14), rf=(.14, .085, .08), rfr=(-24, 0, 0)), rg=(.24, 1.50, -.10), rhd=(-.5, .6, .4), rhp=(.9, -.3, .1), lg=(-.42, 1.16, -.24), sd=(-.7, .1, -.7, 0, 1, 0), lhp=(-.8, -.6, .4))
    return dict(k=1.0, stances=dict(unarmed=fists, unarmed_shield=bash, sword=sword, sword_shield=sword_shield, bow=bow, axe=axe, staff=staff), walk=walk_, cast=cast, die='back',
                town=dict(walk_, hips=(0, 0, 0), head=(0, 0, 0), rg=(.32, .74, -.05), lg=(-.32, .74, -.05), rhp=(.6, 0, 1), lhp=(-.6, 0, 1), lf=(-.11, .085, -.06), rf=(.11, .085, .04), lfr=(12, 0, 0), rfr=(-16, 0, 0)))


def warlock():
    """The Sorcerer's times and his stances for what a Warlock cannot hold (bow, shield); his own for the rest: bent forward, the head up,
    and long things in both hands."""
    base = sorcerer()
    S = dict(at=(.0, .775, .05), hips=(-16, -7, 0), spine=(-2, -9, 0), chest=(-4, -12, 0), neck=(2, 2, 0), head=(18, 22, 0), rg=(.40, .84, -.26), lg=(-.26, .90, -.42), rhp=(.9, .1, .8), lhp=(-.9, .0, .7),
             lf=(-.11, .085, -.26), lfr=(10, 0, 0), lfp=(-.3, 0, -1), rf=(.16, .085, .10), rfr=(-32, 0, 0), rfp=(.5, 0, -1))
    W = put(S, at=(.07, .74, .0), hips=(-40, 0, 0), spine=(-6, -2, 0), chest=(-12, 2, 0), head=(50, 2, 0), lf=(-.08, .085, -.42), rf=(.26, .10, .18), rfr=(-50, -14, 0))
    H = put(S, at=(.03, .69, -.18), hips=(16, -18, 0), spine=(8, -12, 0), chest=(12, -12, 0), neck=(-4, 6, 0), head=(-24, 24, 0), lf=(-.08, .085, -.54), rf=(.20, .11, .14), rfr=(-24, -22, 0))
    # bare hands: a claw torn down across the body
    fists = [S, put(W, rg=(.46, 1.38, .06), rhp=(.8, -.6, .4), lg=(-.06, 1.02, -.52), lhp=(-.8, -.6, .2)), put(H, rg=(.00, 1.04, -.72), rhp=(.9, -.2, .2), lg=(-.42, .92, .10), lhp=(-.8, .2, .8)),
             put(H, hips=(28, -18, 0), rg=(-.26, .74, -.50), rhp=(.9, .3, .1), lg=(-.44, .94, .16), lhp=(-.8, .2, .8))]
    # a two-handed sword or maul: over the right shoulder, then down through the middle
    def hilt(at, d, gap=.115, **kw):
        d = np.array(d, float) / np.linalg.norm(d)
        return dict(rg=at, rhd=tuple(d.round(3).tolist()), lg=tuple((np.array(at) - d * gap).round(3).tolist()), lhd=tuple(d.round(3).tolist()), **kw)
    sword = [put(S, hips=(-24, -5, 0), chest=(-8, -10, 0), head=(30, 18, 0), **hilt((.20, .98, -.34), (.34, .90, .22), rhp=(.9, -.3, .3), lhp=(-.9, -.3, .1))),
             put(W, **hilt((.16, 1.46, -.10), (.16, .42, .90), rhp=(1, .1, -.3), lhp=(-1, .1, -.4))),
             put(H, hips=(4, -20, 0), chest=(2, -14, 0), head=(-6, 26, 0), **hilt((.00, .96, -.68), (-.06, -.04, -1), rhp=(.9, -.2, .3), lhp=(-.9, -.2, .3))),
             put(H, at=(.02, .67, -.18), hips=(10, -24, 0), chest=(4, -16, 0), head=(-10, 28, 0), **hilt((-.08, .74, -.58), (-.22, -.50, -.84), rhp=(.9, .0, .3), lhp=(-.9, .0, .3)))]
    # an axe: carried at the shoulder, swung round from the right
    axe = [put(S, hips=(-22, -6, 0), head=(26, 20, 0), rhp=(.9, -.2, .5), lhp=(-.9, -.2, .3), **pole((.00, .66, -.48), (.46, 1.40, .04), .56, .20)),
           put(W, chest=(-14, 8, 0), rhp=(.9, .2, .2), lhp=(-.8, .3, -.3), **pole((.18, 1.12, -.52), (.62, 1.72, .22), .52, .14)),
           put(H, at=(.02, .68, -.20), hips=(6, -30, 0), spine=(4, -14, 0), rhp=(.9, .2, .2), lhp=(-.9, .2, .2), **pole((.10, .86, -.24), (-.10, .62, -1.12), .54, .16)),
           put(H, at=(.02, .67, -.20), hips=(22, -30, 0), spine=(8, -14, 0), rhp=(.9, .3, .1), lhp=(-.9, .2, .2), **pole((.14, .80, -.26), (-.52, .46, -.86), .52, .16))]
    # a flail (plan item 152): across him in both hands, the ball hanging off its end; whirled up behind the head and swept round
    # in front of him from right to left. The chain and the ball follow by themselves (scripts/remake/figures/flail.gd).
    flail = [put(S, hips=(-20, -10, 0), chest=(-4, -14, 0), head=(24, 26, 0), rhp=(.9, -.4, .4), lhp=(-.9, -.3, .4), **pole((-.24, .74, -.34), (.42, 1.12, -.40), .74, .22)),
             put(W, hips=(-34, 2, 0), chest=(-16, 10, 0), rhp=(.9, .2, .1), lhp=(-.8, .3, -.4), **pole((.02, 1.34, -.42), (.50, 1.74, .06), .72, .20)),
             put(H, at=(.02, .70, -.18), hips=(8, -26, 0), spine=(4, -14, 0), rhp=(.9, .1, .3), lhp=(-.9, .1, .3), **pole((.18, .92, -.22), (.00, .98, -.96), .74, .22)),
             put(H, at=(.02, .69, -.18), hips=(26, -26, 0), spine=(10, -14, 0), rhp=(.9, .3, .1), lhp=(-.9, .2, .2), **pole((.20, .86, -.32), (-.50, .80, -.60), .74, .22))]
    # a staff: its head high before him, brought down on what he means
    staff = [put(S, hips=(-20, -6, 0), head=(24, 20, 0), rhp=(.9, -.3, .4), lhp=(-.9, -.3, .4), **pole((-.30, .42, -.02), (.50, 1.50, -.62), .60, .34)),
             put(W, rhp=(.9, -.1, .4), lhp=(-.8, -.2, -.3), **pole((-.02, .92, -.70), (.52, 1.62, .44), .56, .24)),
             put(H, at=(.02, .72, -.14), hips=(4, -16, 0), rhp=(.9, -.2, .4), lhp=(-.9, .1, .3), **pole((.16, .80, .20), (-.14, 1.00, -1.32), .56, .28)),
             put(H, at=(.02, .70, -.14), hips=(14, -18, 0), rhp=(.9, -.1, .4), lhp=(-.9, .1, .3), **pole((.22, .84, .16), (-.36, .66, -1.24), .56, .28))]
    walk_ = dict(at=(.0, .795, .02), hips=(-8, -8, 0), spine=(0, -8, 0), chest=(0, -10, 0), neck=(0, 2, 0), head=(8, 20, 0), lf=(-.10, .085, 0), rf=(.10, .085, 0), lfp=(-.2, 0, -1), rfp=(.2, 0, -1))
    # a spell: the right hand grips the air before him and tears it back, the left at his side
    cast = dict(put(walk_, at=(.0, .77, -.02), hips=(14, -8, 0), chest=(8, -8, 0), head=(-18, 18, 0), lf=(-.12, .085, -.24), rf=(.15, .085, .14), rfr=(-30, 0, 0)), rg=(.10, 1.30, -.62), rhd=(0, 1, -.15), rhp=(.9, -.6, .2),
                lg=(-.40, .92, .02), sd=(-.7, 0, -.7, 0, 1, 0), lhp=(-.8, -.2, .9))
    st = dict(base['stances'], unarmed=fists, sword=sword, axe=axe, staff=staff, flail=flail)
    # the Blender torso is broader than the Sorcerer's: his inherited bow stand puts a limb 0.024 into the chest
    # capsule at walk start on the new body; carry the left grip a hand's breadth further forward (only adaptation)
    bow0 = dict(st['bow'][0])
    bow0['lg'] = (bow0['lg'][0], bow0['lg'][1], bow0['lg'][2] - .04)
    st['bow'] = [bow0] + st['bow'][1:]
    town = dict(base['town'], at=(0, .800, .01), spine=(0, -6, 0), chest=(0, -9, 0), head=(0, 14, 0), rg=(.31, .75, -.10), lg=(-.31, .75, -.10), lf=(-.10, .085, -.06), rf=(.11, .085, .04))
    return dict(base, stances=st, walk=walk_, cast=cast, town=town, long=('sword', 'flail'))


def bard():
    D = rogue()
    # A fencer's guard, not the Rogue's low carry (owner, 2027-01-01: why does he hold his weapons down?
    # this is not the Rogue). Sword high in front of the chest, point at the enemy; dagger forward under it.
    guard_r = dict(rg=(.26, 1.10, -.30), rhd=(.12, .30, -.95), rhp=(.3, -1, .2))
    guard_l = dict(lg=(-.25, .99, -.30), lhd=(-.18, .05, -.97), lhp=(-.4, -1, .2))
    D['stances']['sword'][0] = put(D['stances']['sword'][0], **dict(guard_r, **guard_l))
    D['stances']['sword_shield'][0] = put(D['stances']['sword_shield'][0], **guard_r)
    return D


# the key at which the blow lands in the baked table; RemakeAnimator stretches the engine's own frame to it
KEY = .56
SETS = {'warrior': (warrior, 1.0), 'barbarian': (warrior, 1.06), 'rogue': (rogue, 1.0), 'bard': (bard, 1.0), 'sorcerer': (sorcerer, 1.0), 'monk': (monk, 1.0), 'warlock': (warlock, 1.0)}
POINT = ('at', 'rg', 'lg', 'rf', 'lf')


def warrior_carry(keys, stance):
    """The walking torso faces forward. Keep both elbows beside it, with the shield leading."""
    for phase, s in keys:
        step = np.cos(2 * np.pi * phase)  # left foot forward, right arm forward
        x, y, _ = s['at']
        if stance.endswith('_shield'):
            s.update(lg=(x - .285, y + .175, -.355 + .025 * step), lhp=(-.55, -1, .6),
                     lhd=(0, 1, -.15), sd=(-.38, .08, -1, 0, 1, 0))
        else:
            s.update(lg=(x - .29, y - .035, -.15 + .095 * step), lhp=(-.55, -.2, 1))
        if stance.startswith('unarmed'):
            s.update(rg=(x + .29, y - .035, -.055 - .095 * step), rhp=(.55, -.2, 1))
        else:
            # The heavier head stays closer to vertical. Let the blade follow the stride.
            mace = stance.startswith('mace')
            travel = .042 if mace else .065
            direction = (.17, 1, -.36 + .05 * step) if mace else (.34, .89, -.48 + .09 * step)
            s.update(rg=(x + .30, y + .105 + .016 * step, -.195 - travel * step),
                     rhp=(.5, -1, .9), rhd=direction)


def pose(F, cls):
    make, k = SETS[cls]
    D = make()

    def sc(s):
        return {a: (tuple(x * k for x in v) if a in POINT else v) for a, v in s.items()}
    F.stands = {}
    for name, (S, W, H, A) in D['stances'].items():
        S, W, H, A = (sc(x) for x in (S, W, H, A))
        F.stands[name] = S
        table(F, 'STAND|' + name, breathe(S), sub=3, loop=True, length=3.2)
        if name == 'bow':
            table(F, 'ATTACK|bow', [(0, S), (KEY * .45, W), (KEY * .85, H), (KEY, H), (KEY + .05, A), (1, S)], action=KEY)
        else:
            table(F, 'ATTACK|' + name, [(0, S), (KEY * .55, W), (KEY * .72, W), (KEY, H), (KEY + .16, A), (1, S)], action=KEY)
        table(F, 'GOTHIT|' + name, hit(S, .07, 12))
        w = put(S, **sc(D['walk']))
        for f in ('rfr', 'lfr'):
            w[f] = (0, 0, 0)
        armed = name not in ('unarmed',)
        g = D.get('gait', {})
        steps = walk(w, stride=g.get('stride', .55), lift=g.get('lift', .09), bob=g.get('bob', .022), twist=g.get('twist', 5) if armed else 9, swing=.03 if armed else .12, lean=g.get('lean', 0), sway=g.get('sway', 0.0))
        if cls == 'warrior' and name in ('sword', 'sword_shield', 'unarmed_shield'):
            if name.startswith('sword'):
                club = name.replace('sword', 'mace')
                club_steps = [(t, dict(s)) for t, s in steps]
                warrior_carry(club_steps, club)
                table(F, 'WALK|' + club, club_steps, sub=1, loop=True)
            warrior_carry(steps, name)
        table(F, 'WALK|' + name, steps, sub=1, loop=True)
        c = put(S, **sc(D['cast']))
        if name in ('unarmed', 'unarmed_shield'):
            c.pop('rhd', None)
        if name not in ('unarmed_shield', 'sword_shield'):
            c.pop('sd', None)
        if name in ('axe', 'staff', 'bow') + D.get('long', ()):          # a long weapon stays in the hands that hold it, raised
            up = .24 * k
            c.update({q: (S[q] if q[-1] in 'dp' else (S[q][0], S[q][1] + up, S[q][2])) for q in ('rg', 'lg', 'rhd', 'lhd', 'rhp', 'lhp') if q in S})
            if 'rhd' not in S:
                c.pop('rhd', None)
        table(F, 'SPELL|' + name, [(0, S), (.40, c), (.68, c), (1, S)], action=.62)
        if 'shield' in name:
            b = put(S, at=(S['at'][0], S['at'][1] - .04 * k, S['at'][2] + .02), chest=(0, -4, 0), lg=(.02 * k, 1.06 * k, -.38 * k), sd=(0, .1, -1, 0, 1, 0))
            table(F, 'BLOCK|' + name, [(0, S), (.4, b), (1, b)])
    T = sc(D['town'])
    F.meta['town_hand'] = {'axe': 'L', 'staff': 'R' if cls in ('sorcerer', 'warlock') else 'L', 'bow': 'L', 'mace': 'R', 'mace_shield': 'R'}
    for name, (st, wk) in town_holds(cls, k).items():
        table(F, 'STAND|%s|town' % name, breathe(put(T, **st), 1.2, .006), sub=3, loop=True, length=3.4)
        g = D.get('gait', {})
        table(F, 'WALK|%s|town' % name, walk(put(T, **wk), stride=g.get('stride', .55), lift=g.get('lift', .09), bob=g.get('bob', .022), twist=8, swing=.15 if name == '' else .07, sway=g.get('sway', 0.0)), sub=1, loop=True)
    table(F, 'DEATH', fall(sc(D['stances']['unarmed'][0]), D['die'], flat=.11 * k, spread=.34 * k, legs=.33 * k))


def town_holds(cls, k):
    """How each weapon is carried in Tristram: (standing, walking). A sword hangs at the hip, so '' serves it too."""
    sh = dict(lg=(-.33 * k, .76 * k, -.06), sd=(-1, .02, -.12, 0, 1, 0), lhp=(-.7, 0, 1))
    club = dict(rhd=(.08, -.60, -1))
    bow = dict(lg=(-.32 * k, .72 * k, -.06), lhd=(.02, .05, -1, 0, 1, 0))
    axe = dict(lg=(-.32 * k, .72 * k, -.04), lhd={'warrior': (0, -.55, -1), 'barbarian': (0, -.55, -1), 'monk': (0, .42, -1)}.get(cls, (0, -.12, -1)))
    post = dict(lg=(-.30 * k, .84 * k, -.30), lhd=(.02, 1, .02), lhp=(-.8, -.6, .6))
    staff = {'warrior': (post, put(post, lhd=(.02, 1, -.38))), 'rogue': (post, dict(lg=(-.28, .72, -.06), lhd=(0, .03, -1))),
             'sorcerer': (dict(rg=(.34, .76, -.12), rhd=(0, -.42, -1)), dict(rg=(.34, .78, -.12), rhd=(0, .12, -1))),
             'monk': (dict(lg=(-.34, .78, -.10), lhd=(0, .5, -1)),) * 2}[{'barbarian': 'warrior', 'bard': 'rogue', 'warlock': 'sorcerer'}.get(cls, cls)]
    flail = {'flail': (dict(rg=(.34, .80, -.14), rhd=(.10, 1, -.26)),) * 2} if cls == 'warlock' else {}
    return {**flail, '': ({}, {}), 'unarmed_shield': (sh, sh), 'mace': (club, club), 'mace_shield': (dict(sh, **club),) * 2, 'bow': (bow, bow), 'axe': (axe, axe), 'staff': staff}
