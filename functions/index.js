import {onRequest} from "firebase-functions/v2/https";
import {setGlobalOptions} from "firebase-functions/v2";

setGlobalOptions({
  region: "australia-southeast1",
  maxInstances: 3,
});

export const healthCheck = onRequest((req, res) => {
  res.status(200).json({
    ok: true,
    service: "yezor-functions",
    project: "yezor-seraph",
  });
});
