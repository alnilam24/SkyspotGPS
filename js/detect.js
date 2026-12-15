// Fahrzeugerkennung direkt auf dem Gerät (TensorFlow.js + COCO-SSD). Kein Server nötig.
import { COCO_TO_TYPE } from './data.js';

let modelPromise = null;
export function loadDetector() {
  if (!modelPromise) modelPromise = window.cocoSsd.load({ base: 'lite_mobilenet_v2' });
  return modelPromise;
}

// Liefert das größte erkannte Fahrzeug: { type, score, box:[x,y,w,h] } oder null
export async function detectVehicle(canvas) {
  const model = await loadDetector();
  const preds = await model.detect(canvas, 10, 0.35);
  const vehicles = preds.filter(p => COCO_TO_TYPE[p.class]);
  if (!vehicles.length) return null;
  vehicles.sort((a, b) => b.bbox[2] * b.bbox[3] * b.score - a.bbox[2] * a.bbox[3] * a.score);
  const v = vehicles[0];
  return { type: COCO_TO_TYPE[v.class], score: v.score, box: v.bbox };
}
