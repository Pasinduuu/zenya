import { initializeApp, applicationDefault } from "firebase-admin/app";
import { getAuth } from "firebase-admin/auth";

initializeApp({
  credential: applicationDefault(),
  projectId: "yezor-seraph",
});

const email = "reviewer@yezor.app";
const password = process.env.REVIEWER_PASSWORD;

if (!password) {
  throw new Error("REVIEWER_PASSWORD is not set");
}

try {
  const user = await getAuth().createUser({
    email,
    password,
    emailVerified: true,
    displayName: "Yezor App Reviewer",
  });

  console.log("Created reviewer account");
  console.log("UID:", user.uid);
  console.log("Email:", user.email);
} catch (error) {
  console.error(error);
  process.exit(1);
}
