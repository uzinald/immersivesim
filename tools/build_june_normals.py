"""Build June's 24 room normals from the upscaled RGBA sprites.

Trace cross sections in a 416 x 864 grid (one quarter of the PNG size).
Tables advance in 15 degree steps. Each pair gives the
left and right contour at the corresponding row, including occluded edges.
"""
from pathlib import Path

import cv2
import numpy as np
from PIL import Image

ART = Path(__file__).resolve().parents[1] / "art" / "june_turn"
SCALE = 2  # Two normal samples per grid unit, half the drawing resolution.

# Shoulder, ribs, waist, hips and pelvis.
TORSO = [
    [(115,301),(131,286),(158,259),(129,289),(114,302),(161,254)],
    [(131,312),(138,282),(165,257),(137,291),(128,311),(172,260)],
    [(149,306),(145,278),(164,255),(142,292),(134,306),(179,261)],
    [(156,296),(149,273),(161,253),(148,289),(142,303),(178,260)],
    [(157,285),(151,266),(164,248),(154,281),(148,300),(177,264)],
    [(166,278),(155,253),(169,244),(161,275),(161,319),(176,289)],
    [(182,258),(159,259),(170,263),(166,283),(166,310),(180,275)],
]
# Thigh, knee, calf and ankle, far leg first.
LEGS = [
    ([(100,208),(103,208),(135,194),(119,192),(137,170),(138,174)],
     [(208,316),(209,315),(223,283),(227,299),(249,284),(247,282)]),
    ([(114,216),(117,210),(139,194),(132,202),(149,182),(150,186)],
     [(211,323),(207,320),(214,280),(229,302),(250,291),(252,289)]),
    ([(119,220),(122,205),(142,195),(138,208),(155,188),(159,195)],
     [(214,323),(202,319),(207,276),(226,300),(246,291),(251,289)]),
    ([(128,227),(131,198),(145,198),(145,215),(162,196),(165,205)],
     [(218,322),(198,316),(201,271),(221,295),(241,289),(248,287)]),
    ([(141,236),(141,196),(148,199),(158,222),(176,211),(182,224)],
     [(223,309),(184,298),(181,259),(209,283),(227,281),(238,279)]),
    ([(154,247),(147,200),(154,206),(167,228),(186,222),(194,231)],
     [(210,312),(176,295),(167,249),(198,273),(216,272),(230,270)]),
    ([(166,246),(158,211),(157,215),(178,228),(196,233),(207,242)],
     [(189,307),(163,283),(170,235),(189,257),(204,254),(212,252)]),
]
# Heel center and toe center for each foot.
FEET = [
    [(155,788,155,839),(265,788,264,839)],
    [(166,788,139,830),(270,800,238,848)],
    [(177,786,142,826),(270,801,229,849)],
    [(186,786,147,822),(268,801,219,849)],
    [(204,781,150,813),(268,805,205,850)],
    [(214,780,155,808),(263,805,187,849)],
    [(219,782,169,804),(247,805,174,842)],
]
# Shoulder, elbow, wrist, fingertips.
ARMS = [
    ([(107,150),(115,147),(77,99),(69,92)], [(266,307),(269,300),(318,339),(325,347)]),
    ([(124,160),(125,157),(91,113),(83,110)], [(276,315),(282,315),(329,348),(331,357)]),
    ([(148,181),(132,164),(98,119),(92,119)], [(271,313),(282,315),(326,346),(326,357)]),
    ([(154,187),(142,171),(108,132),(102,130)], [(265,309),(281,312),(315,337),(313,349)]),
    ([(151,184),(160,188),(128,149),(123,141)], [(238,293),(266,300),(292,315),(282,324)]),
    ([(173,193),(173,193),(145,159),(139,159)], [(220,275),(249,287),(264,288),(254,294)]),
    (None, [(196,250),(230,264),(211,242),(201,243)]),
]
# Hair mass, face, nose and the two hanging locks (x, y, horizontal/vertical radius).
HEADS = [
    (206,104,93,207,124,46,208,156,250),
    (212,103,89,192,123,42,184,149,236),
    (213,101,87,189,122,39,175,147,231),
    (215,100,83,184,121,34,166,146,225),
    (216,99,76,180,124,30,161,149,205),
    (215,100,72,179,125,25,160,153,190),
    (217,99,69,182,124,25,155,166,172),
]
# Far and near upper contours, traced independently at each angle.
CHEST = [
    [(165,280,45,50),(252,280,45,50)],
    [(159,280,42,48),(209,279,56,51)],
    [(151,280,34,46),(199,279,49,52)],
    [(147,281,29,44),(186,280,47,52)],
    [(152,282,31,44),(201,280,47,51)],
    [(157,283,33,43),(188,279,43,52)],
    [(162,288,30,40),(178,281,34,49)],
]


def blur(field, sigma):
    return cv2.GaussianBlur(field, (0, 0), sigma * SCALE)


class Relief:
    def __init__(self, image):
        self.rgba = np.asarray(image, dtype=np.float32) / 255
        self.slopes = np.zeros((*self.rgba.shape[:2], 2), np.float32)

    def volume(self, rows, edges, cap, depth=0.8, feather=3, fade_end=0):
        # Evaluate only the bounding rectangle of this rounded volume.
        left, right = np.array(edges, np.float32).T
        x0 = int(left.min() - feather) * SCALE
        x1 = int(right.max() + feather) * SCALE
        y0 = max(0, rows[0] - feather) * SCALE
        y1 = min(864, rows[-1] + feather) * SCALE
        y, x = np.ogrid[y0:y1, x0:x1]
        x = (x + 0.5) / SCALE
        y = (y + 0.5) / SCALE
        center = np.interp(y, rows, (left + right) / 2)
        radius = np.interp(y, rows, (right - left) / 2)
        across = (x - center) / radius
        up = (np.maximum(rows[0] + cap - y, 0) -
              np.maximum(y - rows[-1] + cap, 0)) / cap
        distance = np.hypot(across, up)
        coverage = np.clip(0.5 + (1 - distance) * radius / feather, 0, 1)
        if fade_end:
            # Blend into both thighs without a transverse ridge across the hips.
            coverage *= np.clip((rows[-1] - y) / fade_end, 0, 1)
        slope = np.stack((across, np.broadcast_to(up, across.shape)), axis=-1)
        slope *= (depth / np.sqrt(np.maximum(0.22, 1 - distance**2)))[..., None]
        region = self.slopes[y0:y1, x0:x1]
        region += (slope - region) * coverage[..., None]

    def oval(self, x, y, rx, ry, depth=0.8, feather=5):
        self.volume([y - ry, y + ry], [(x - rx, x + rx)] * 2, ry, depth, feather)

    def leg(self, edges, foot):
        self.volume([382, 487, 605, 655, 730, 803], edges, 43)
        heel, top, toe, bottom = foot
        self.volume([top - 24, top, bottom - 9, bottom + 3],
                    [(heel - 17, heel + 17), (heel - 21, heel + 21),
                     (toe - 27, toe + 27), (toe - 25, toe + 25)], 12, 0.65, 12)

    def arm(self, edges):
        self.volume([187, 338, 447, 525], edges, 20, 0.75)

    def save(self, angle):
        alpha = self.rgba[:, :, 3]
        value = self.rgba[:, :, :3].mean(axis=2)
        # Exclude ink from the painted detail and roll normals at the actual silhouette.
        support = alpha * np.clip((value - 0.32) * 4, 0, 1)
        local = blur(value * support, 6) / np.maximum(blur(support, 6), 0.001)
        detail = blur((value - local) * support, 1.5)
        dy, dx = np.gradient(detail * 5 + blur(alpha, 4) * 4)
        slopes = blur(self.slopes, 1.8) + SCALE * np.stack((-dx, dy), axis=-1)
        normal = np.dstack((slopes, np.ones_like(alpha)))
        normal /= np.linalg.norm(normal, axis=2, keepdims=True)
        normal[blur(alpha, 3) < 0.001] = (0, 0, 1)
        Image.fromarray(np.rint(127.5 * (normal + 1)).astype(np.uint8)).save(
            ART / f"june_{angle:03}_normal.png")


# Rear views from 105 to 180 degrees. The arm crosses in front of the
# pelvis near profile, then clears the silhouette toward the back.
REAR_TORSO = [
    [(174,251),(148,258),(165,259),(166,283),(159,301),(169,268)],
    [(155,261),(149,272),(161,245),(146,286),(126,307),(160,277)],
    [(140,271),(155,284),(142,241),(131,289),(131,309),(162,278)],
    [(127,282),(140,274),(146,244),(125,277),(119,314),(154,279)],
    [(117,291),(138,277),(155,247),(121,290),(108,307),(141,270)],
    [(111,298),(133,280),(156,251),(117,291),(101,310),(139,272)],
]
REAR_LEGS = [
    ([(185,274),(192,283),(185,243),(206,265),(214,251),(226,262)],
     [(165,274),(149,252),(148,213),(161,234),(175,225),(189,231)]),
    ([(182,276),(190,287),(193,251),(213,274),(225,261),(235,268)],
     [(145,258),(112,228),(145,205),(149,225),(161,217),(175,211)]),
    ([(193,291),(204,295),(203,259),(220,281),(231,268),(232,265)],
     [(131,244),(126,225),(140,201),(139,215),(150,205),(161,196)]),
    ([(200,301),(214,317),(210,268),(219,288),(236,274),(239,271)],
     [(124,225),(114,219),(135,197),(128,203),(141,192),(150,184)]),
    ([(201,290),(210,310),(215,275),(220,293),(237,278),(239,274)],
     [(121,217),(105,208),(132,194),(120,196),(135,181),(141,175)]),
    ([(201,291),(206,311),(218,280),(219,293),(233,279),(236,270)],
     [(117,209),(100,205),(132,194),(115,190),(131,173),(135,169)]),
]
REAR_FEET = [
    [(241,777,185,808),(211,793,159,836)],
    [(250,779,214,813),(194,794,157,837)],
    [(248,781,218,813),(182,794,146,836)],
    [(255,781,231,815),(168,791,146,832)],
    [(257,780,241,818),(157,788,148,827)],
    [(253,781,258,826),(152,781,150,826)],
]
REAR_ARMS = [
    (None, [(181,239),(191,230),(154,187),(148,184)]),
    (None, [(174,232),(186,223),(126,163),(115,151)]),
    ([(233,274),(256,286),(272,298),(280,300)], [(144,195),(142,181),(100,125),(88,119)]),
    ([(242,282),(267,300),(281,309),(285,310)], [(127,174),(121,158),(79,101),(63,95)]),
    ([(246,291),(273,309),(303,329),(309,341)], [(117,162),(104,147),(66,85),(52,82)]),
    ([(250,298),(274,313),(316,340),(321,349)], [(111,156),(93,135),(60,81),(51,79)]),
]
# Hair, shoulder blades and hips, far side first.
REAR_HEADS = [(216,68),(211,73),(207,83),(207,90),(205,96),(205,98)]
SHOULDERS = [
    [(235,249,24,62)], [(238,243,32,61)], [(247,241,32,59)],
    [(240,244,36,56),(180,242,31,57)], [(244,244,36,55),(172,244,36,55)],
    [(244,244,37,55),(165,244,37,55)],
]
HIPS = [
    [(237,443,64,65)], [(244,444,63,66)],
    [(268,440,41,61),(203,444,68,68)],
    [(267,440,50,62),(177,444,63,68)],
    [(258,441,53,64),(161,444,56,67)],
    [(257,441,54,65),(153,441,53,65)],
]


def rear(r, index):
    far, near = REAR_ARMS[index]
    if far:
        r.arm(far)
    for leg, foot in zip(REAR_LEGS[index], REAR_FEET[index]):
        r.leg(leg, foot)
    r.volume([138, 199, 280, 343, 395, 451, 467],
             [(191, 231), *REAR_TORSO[index]], 24, 0.64, 8, fade_end=55)
    if index < 3:
        r.oval(165 - index * 10, 282, 42 - index * 5, 48, 0.72, 8)
    for shape in SHOULDERS[index]:
        r.oval(*shape, 0.38, 20)
    for shape in HIPS[index]:
        r.oval(*shape, 0.7, 14)
    r.arm(near)
    center, radius = REAR_HEADS[index]
    r.oval(center, 103, radius, 82)
    r.oval(center, 93, radius - 16, 70, 0.72, 16)
    if index < 2:
        r.oval(156 - 10 * index, 151, 8, 64, 0.55)


# Opposite views differ slightly in stance. Register the mirrored volumes
# at the hair, shoulders, hands, knees, calves and feet before adding detail.
# Each offset moves the corresponding center in the left-facing grid.
OFFSETS = {
    15:  (5,1,-6,-5,-4,-6),
    30:  (8,-3,-11,-4,-4,-6),
    45:  (3,-9,-13,-9,-6,-13),
    60:  (1,-9,-8,-8,-4,-8),
    75:  (3,-6,-7,-9,-5,-4),
    90:  (4,-4,-7,-5,0,0),
    105: (4,1,-6,-2,0,13),
    120: (7,3,0,0,12,24),
    135: (11,6,1,4,5,12),
    150: (12,8,12,4,9,15),
    165: (9,10,14,5,9,10),
}


def opposite(r, angle):
    height, width = r.slopes.shape[:2]
    y, x = np.indices((height, width), dtype=np.float32)
    shift = np.interp(y[:, 0] / SCALE, [110, 230, 475, 605, 730, 825], OFFSETS[angle])
    source_x = width - 1 - x - (shift * SCALE).astype(np.float32)[:, None]
    r.slopes = cv2.remap(r.slopes, source_x, y, cv2.INTER_LINEAR)
    r.slopes[:, :, 0] *= -1


def front(r, index):
    far, near = ARMS[index]
    if far and index >= 2:
        r.arm(far)
    r.leg(LEGS[index][0], FEET[index][0])
    r.leg(LEGS[index][1], FEET[index][1])
    r.volume([138, 199, 280, 343, 395, 451, 467],
             [(191, 231), *TORSO[index]], 24, 0.62, 8, fade_end=63)
    if index < 2:
        r.arm(far)
    if index >= 5:
        r.oval(260, 445, 55, 58, 0.65, 17)
    for oval in CHEST[index]:
        r.oval(*oval, 0.78, 8)
    r.arm(near)
    hx, hy, width, fx, fy, radius, nose, left, right = HEADS[index]
    r.oval(hx, hy, width, 82)
    r.oval(fx, fy, radius, 53, 0.65, 7)
    r.oval(nose, fy + 20, 6, 10, 0.42)
    for x in (left, right):
        r.oval(x, 150, 9, 65, 0.52)


def build(view):
    angle = view * 15
    with Image.open(ART / f"june_{angle:03}.png") as image:
        r = Relief(image.resize((416 * SCALE, 864 * SCALE)))
    index = min(view, 24 - view)
    if index <= 6:
        front(r, index)
    else:
        rear(r, index - 7)
    if view > 12:
        opposite(r, index * 15)
    r.save(angle)


if __name__ == "__main__":
    for view in range(24):
        build(view)
