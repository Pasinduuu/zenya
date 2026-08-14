const {
  onCall,
  HttpsError,
} = require("firebase-functions/v2/https");

const {
  onSchedule,
} = require("firebase-functions/v2/scheduler");

const {
  getFirestore,
  FieldValue,
  Timestamp,
} = require("firebase-admin/firestore");

const db = getFirestore();

const REGION = "australia-southeast1";
const QUEUE_STALE_SECONDS = 45;
const ROOM_DURATION_MINUTES = 30;

function requireAuthentication(request) {
  const uid = request.auth?.uid;

  if (!uid) {
    throw new HttpsError(
      "unauthenticated",
      "You must be signed in.",
    );
  }

  return uid;
}

function text(value, maximumLength = 120) {
  return String(value ?? "")
    .trim()
    .slice(0, maximumLength);
}

function stringList(value, maximumItems = 30) {
  if (!Array.isArray(value)) {
    return [];
  }

  return [...new Set(
    value
      .map((item) => text(item, 80))
      .filter(Boolean),
  )].slice(0, maximumItems);
}

function integer(
  value,
  fallback,
  minimum,
  maximum,
) {
  const parsed = Number.parseInt(value, 10);

  if (!Number.isFinite(parsed)) {
    return fallback;
  }

  return Math.min(
    maximum,
    Math.max(minimum, parsed),
  );
}

function hasIntersection(first, second) {
  const secondSet = new Set(second);

  return first.some((value) => secondSet.has(value));
}

function timestampIsFresh(value, maximumAgeSeconds) {
  if (!(value instanceof Timestamp)) {
    return false;
  }

  const ageMilliseconds =
    Date.now() - value.toMillis();

  return ageMilliseconds >= 0 &&
    ageMilliseconds <= maximumAgeSeconds * 1000;
}

function matchesPreferences(me, candidate) {
  const myMode = text(me.mode || "text");
  const candidateMode = text(candidate.mode || "text");

  if (myMode !== candidateMode) {
    return false;
  }

  const candidateGender = text(candidate.gender);
  const candidateAge = integer(
    candidate.age,
    0,
    0,
    120,
  );

  const candidateCountry = text(
    candidate.country,
  ).toLowerCase();

  const candidateCity = text(
    candidate.city,
  ).toLowerCase();

  const selectedGenders =
    stringList(me.selectedGenders);

  const selectedDesires =
    stringList(me.selectedDesires);

  const selectedLookingFor =
    stringList(me.selectedLookingFor);

  const candidateDesires =
    stringList(candidate.desires);

  const candidateLookingFor =
    stringList(candidate.lookingFor);

  const filterCountry = text(
    me.filterCountry,
  ).toLowerCase();

  const filterCity = text(
    me.filterCity,
  ).toLowerCase();

  const ageMin = integer(
    me.ageMin,
    18,
    18,
    100,
  );

  const ageMax = integer(
    me.ageMax,
    100,
    18,
    100,
  );

  if (
    selectedGenders.length > 0 &&
    !selectedGenders.includes(candidateGender)
  ) {
    return false;
  }

  if (
    selectedDesires.length > 0 &&
    !hasIntersection(
      selectedDesires,
      candidateDesires,
    )
  ) {
    return false;
  }

  if (
    selectedLookingFor.length > 0 &&
    !hasIntersection(
      selectedLookingFor,
      candidateLookingFor,
    )
  ) {
    return false;
  }

  if (
    filterCountry &&
    filterCountry !== candidateCountry
  ) {
    return false;
  }

  if (
    filterCity &&
    filterCity !== candidateCity
  ) {
    return false;
  }

  if (
    candidateAge < ageMin ||
    candidateAge > ageMax
  ) {
    return false;
  }

  return true;
}

function compatibilityScore(me, candidate) {
  let score = 0;

  const selectedGenders =
    stringList(me.selectedGenders);

  const selectedDesires =
    stringList(me.selectedDesires);

  const selectedLookingFor =
    stringList(me.selectedLookingFor);

  const candidateDesires =
    stringList(candidate.desires);

  const candidateLookingFor =
    stringList(candidate.lookingFor);

  if (
    selectedGenders.includes(
      text(candidate.gender),
    )
  ) {
    score += 30;
  }

  if (
    hasIntersection(
      selectedLookingFor,
      candidateLookingFor,
    )
  ) {
    score += 25;
  }

  if (
    hasIntersection(
      selectedDesires,
      candidateDesires,
    )
  ) {
    score += 20;
  }

  if (
    text(me.filterCountry).toLowerCase() ===
    text(candidate.country).toLowerCase()
  ) {
    score += 15;
  }

  const ageMin = integer(
    me.ageMin,
    18,
    18,
    100,
  );

  const ageMax = integer(
    me.ageMax,
    100,
    18,
    100,
  );

  const preferredMiddle =
    (ageMin + ageMax) / 2;

  const ageDifference = Math.abs(
    integer(candidate.age, 0, 0, 120) -
      preferredMiddle,
  );

  score += Math.max(
    0,
    10 - Math.min(10, ageDifference),
  );

  return Math.round(score);
}

async function blockedEitherWay(
  firstUserId,
  secondUserId,
) {
  const [
    firstBlock,
    secondBlock,
  ] = await Promise.all([
    db.collection("users")
      .doc(firstUserId)
      .collection("blocks")
      .doc(secondUserId)
      .get(),

    db.collection("users")
      .doc(secondUserId)
      .collection("blocks")
      .doc(firstUserId)
      .get(),
  ]);

  return firstBlock.exists || secondBlock.exists;
}

async function safePublicUser(uid) {
  const snapshot = await db
    .collection("users")
    .doc(uid)
    .get();

  if (!snapshot.exists) {
    throw new HttpsError(
      "not-found",
      "User profile was not found.",
    );
  }

  const user = snapshot.data() || {};

  if (
    user.suspended === true ||
    user.accountStatus === "suspended" ||
    user.accountStatus === "deleted"
  ) {
    throw new HttpsError(
      "permission-denied",
      "This account cannot use Instant Chat.",
    );
  }

  const age = integer(
    user.age,
    0,
    0,
    120,
  );

  if (age < 18) {
    throw new HttpsError(
      "permission-denied",
      "Instant Chat is available only to users aged 18 or older.",
    );
  }

  return {
    displayName: text(
      user.displayName ||
      user.fullName ||
      "Yezor User",
      80,
    ),
    mainPhotoUrl: text(
      user.mainPhotoUrl ||
      user.photoUrl,
      1000,
    ),
    age,
    gender: text(user.gender),
    desires: stringList(user.desires),
    lookingFor: stringList(user.lookingFor),
    country: text(
      user.country ||
      user.location?.country,
    ),
    city: text(
      user.city ||
      user.location?.city,
    ),
    verified:
      user.verified === true ||
      user.isVerified === true,
  };
}

exports.joinInstantChatQueue = onCall(
  {
    region: REGION,
    timeoutSeconds: 30,
    memory: "256MiB",
  },
  async (request) => {
    const uid = requireAuthentication(request);
    const input = request.data || {};
    const user = await safePublicUser(uid);

    const selectedGenders =
      stringList(input.selectedGenders);

    const selectedDesires =
      stringList(input.selectedDesires);

    const selectedLookingFor =
      stringList(input.selectedLookingFor);

    const ageMin = integer(
      input.ageMin,
      18,
      18,
      100,
    );

    const ageMax = integer(
      input.ageMax,
      60,
      18,
      100,
    );

    if (selectedGenders.length === 0) {
      throw new HttpsError(
        "invalid-argument",
        "Select at least one gender.",
      );
    }

    if (selectedLookingFor.length === 0) {
      throw new HttpsError(
        "invalid-argument",
        "Select what you are looking for.",
      );
    }

    if (ageMin > ageMax) {
      throw new HttpsError(
        "invalid-argument",
        "The minimum age cannot exceed the maximum age.",
      );
    }

    const mode =
      input.mode === "video"
        ? "video"
        : "text";

    const queueRef = db
      .collection("instantChatUsers")
      .doc(uid);

    await db.runTransaction(
      async (transaction) => {
        const queueSnapshot =
          await transaction.get(queueRef);

        const queue =
          queueSnapshot.data() || {};

        if (
          queue.status === "matched" &&
          text(queue.sessionId)
        ) {
          const roomRef = db
            .collection("instantChats")
            .doc(text(queue.sessionId));

          const roomSnapshot =
            await transaction.get(roomRef);

          if (
            roomSnapshot.exists &&
            roomSnapshot.data()?.status === "active"
          ) {
            throw new HttpsError(
              "already-exists",
              "You already have an active Instant Chat.",
            );
          }
        }

        transaction.set(
          queueRef,
          {
            uid,
            ...user,
            selectedGenders,
            selectedDesires,
            selectedLookingFor,
            filterCountry: text(
              input.country,
            ),
            filterCity: text(
              input.city,
            ),
            ageMin,
            ageMax,
            mode,
            status: "searching",
            sessionId: null,
            matchedUserId: null,
            matchedAt: null,
            lastHeartbeatAt:
              FieldValue.serverTimestamp(),
            updatedAt:
              FieldValue.serverTimestamp(),
            createdAt:
              queueSnapshot.exists
                ? queue.createdAt ||
                  FieldValue.serverTimestamp()
                : FieldValue.serverTimestamp(),
          },
          { merge: true },
        );
      },
    );

    return {
      success: true,
      status: "searching",
    };
  },
);

exports.findInstantChatMatch = onCall(
  {
    region: REGION,
    timeoutSeconds: 45,
    memory: "256MiB",
  },
  async (request) => {
    const uid = requireAuthentication(request);

    const myQueueRef = db
      .collection("instantChatUsers")
      .doc(uid);

    const myQueueSnapshot =
      await myQueueRef.get();

    if (!myQueueSnapshot.exists) {
      throw new HttpsError(
        "failed-precondition",
        "Join the Instant Chat queue first.",
      );
    }

    const myQueue =
      myQueueSnapshot.data() || {};

    if (
      myQueue.status === "matched" &&
      text(myQueue.sessionId) &&
      text(myQueue.matchedUserId)
    ) {
      return {
        matched: true,
        sessionId: text(myQueue.sessionId),
        otherUserId:
          text(myQueue.matchedUserId),
      };
    }

    if (myQueue.status !== "searching") {
      return {
        matched: false,
        status: text(myQueue.status),
      };
    }

    const searchSnapshot = await db
      .collection("instantChatUsers")
      .where("status", "==", "searching")
      .limit(100)
      .get();

    const candidates = [];

    for (const document of searchSnapshot.docs) {
      if (document.id === uid) {
        continue;
      }

      const candidate = document.data();

      if (
        !timestampIsFresh(
          candidate.lastHeartbeatAt,
          QUEUE_STALE_SECONDS,
        )
      ) {
        continue;
      }

      if (
        !matchesPreferences(
          myQueue,
          candidate,
        ) ||
        !matchesPreferences(
          candidate,
          myQueue,
        )
      ) {
        continue;
      }

      if (
        await blockedEitherWay(
          uid,
          document.id,
        )
      ) {
        continue;
      }

      const myRecentMatches =
        stringList(myQueue.recentMatches, 20);

      const candidateRecentMatches =
        stringList(
          candidate.recentMatches,
          20,
        );

      if (
        myRecentMatches.includes(document.id) ||
        candidateRecentMatches.includes(uid)
      ) {
        continue;
      }

      candidates.push({
        id: document.id,
        data: candidate,
        score:
          compatibilityScore(
            myQueue,
            candidate,
          ) +
          compatibilityScore(
            candidate,
            myQueue,
          ),
        waitingSince:
          candidate.createdAt instanceof Timestamp
            ? candidate.createdAt.toMillis()
            : Date.now(),
      });
    }

    candidates.sort((first, second) => {
      if (second.score !== first.score) {
        return second.score - first.score;
      }

      return first.waitingSince -
        second.waitingSince;
    });

    for (const candidate of candidates) {
      const candidateRef = db
        .collection("instantChatUsers")
        .doc(candidate.id);

      try {
        const result = await db.runTransaction(
          async (transaction) => {
            const [
              latestMeSnapshot,
              latestCandidateSnapshot,
            ] = await Promise.all([
              transaction.get(myQueueRef),
              transaction.get(candidateRef),
            ]);

            const latestMe =
              latestMeSnapshot.data();

            const latestCandidate =
              latestCandidateSnapshot.data();

            if (
              !latestMe ||
              !latestCandidate ||
              latestMe.status !== "searching" ||
              latestCandidate.status !== "searching"
            ) {
              throw new Error(
                "Candidate is no longer available.",
              );
            }

            if (
              !timestampIsFresh(
                latestMe.lastHeartbeatAt,
                QUEUE_STALE_SECONDS,
              ) ||
              !timestampIsFresh(
                latestCandidate.lastHeartbeatAt,
                QUEUE_STALE_SECONDS,
              )
            ) {
              throw new Error(
                "Queue entry is stale.",
              );
            }

            if (
              !matchesPreferences(
                latestMe,
                latestCandidate,
              ) ||
              !matchesPreferences(
                latestCandidate,
                latestMe,
              )
            ) {
              throw new Error(
                "Preferences changed.",
              );
            }

            const roomRef = db
              .collection("instantChats")
              .doc();

            const expiry = Timestamp.fromMillis(
              Date.now() +
              ROOM_DURATION_MINUTES *
                60 *
                1000,
            );

            transaction.create(
              roomRef,
              {
                sessionId: roomRef.id,
                participants: [
                  uid,
                  candidate.id,
                ],
                participantIds: [
                  uid,
                  candidate.id,
                ],
                status: "active",
                mode: text(
                  latestMe.mode || "text",
                ),
                channelName:
                  `instant_${roomRef.id}`,
                createdBy: uid,
                compatibilityScore:
                  candidate.score,
                typing: {
                  [uid]: false,
                  [candidate.id]: false,
                },
                unreadCounts: {
                  [uid]: 0,
                  [candidate.id]: 0,
                },
                lastReadAt: {},
                skippedBy: [],
                blockedBy: [],
                reportedBy: [],
                messageCount: 0,
                expiresAt: expiry,
                createdAt:
                  FieldValue.serverTimestamp(),
                updatedAt:
                  FieldValue.serverTimestamp(),
                endedAt: null,
              },
            );

            transaction.update(
              myQueueRef,
              {
                status: "matched",
                sessionId: roomRef.id,
                matchedUserId:
                  candidate.id,
                matchedAt:
                  FieldValue.serverTimestamp(),
                recentMatches:
                  FieldValue.arrayUnion(
                    candidate.id,
                  ),
                updatedAt:
                  FieldValue.serverTimestamp(),
              },
            );

            transaction.update(
              candidateRef,
              {
                status: "matched",
                sessionId: roomRef.id,
                matchedUserId: uid,
                matchedAt:
                  FieldValue.serverTimestamp(),
                recentMatches:
                  FieldValue.arrayUnion(uid),
                updatedAt:
                  FieldValue.serverTimestamp(),
              },
            );

            return {
              matched: true,
              sessionId: roomRef.id,
              otherUserId:
                candidate.id,
              compatibilityScore:
                candidate.score,
            };
          },
        );

        const otherUser =
          await safePublicUser(
            result.otherUserId,
          );

        return {
          ...result,
          otherUserName:
            otherUser.displayName,
          otherUserPhoto:
            otherUser.mainPhotoUrl,
        };
      } catch (_) {
        // Another function may have matched this
        // candidate first. Try the next candidate.
      }
    }

    return {
      matched: false,
      status: "searching",
    };
  },
);

exports.instantChatHeartbeat = onCall(
  {
    region: REGION,
    timeoutSeconds: 15,
    memory: "128MiB",
  },
  async (request) => {
    const uid = requireAuthentication(request);

    const queueRef = db
      .collection("instantChatUsers")
      .doc(uid);

    const snapshot = await queueRef.get();

    if (!snapshot.exists) {
      return {
        success: false,
        status: "not-in-queue",
      };
    }

    await queueRef.set(
      {
        lastHeartbeatAt:
          FieldValue.serverTimestamp(),
        updatedAt:
          FieldValue.serverTimestamp(),
      },
      { merge: true },
    );

    return { success: true };
  },
);

exports.leaveInstantChatQueue = onCall(
  {
    region: REGION,
    timeoutSeconds: 30,
    memory: "256MiB",
  },
  async (request) => {
    const uid = requireAuthentication(request);

    const queueRef = db
      .collection("instantChatUsers")
      .doc(uid);

    await db.runTransaction(
      async (transaction) => {
        const queueSnapshot =
          await transaction.get(queueRef);

        if (!queueSnapshot.exists) {
          return;
        }

        const queue =
          queueSnapshot.data() || {};

        const sessionId =
          text(queue.sessionId);

        if (sessionId) {
          const roomRef = db
            .collection("instantChats")
            .doc(sessionId);

          const roomSnapshot =
            await transaction.get(roomRef);

          if (roomSnapshot.exists) {
            const room =
              roomSnapshot.data() || {};

            if (
              room.status === "active" &&
              Array.isArray(
                room.participantIds,
              ) &&
              room.participantIds.includes(uid)
            ) {
              transaction.set(
                roomRef,
                {
                  status: "ended",
                  endedBy: uid,
                  endReason: "left_queue",
                  endedAt:
                    FieldValue.serverTimestamp(),
                  updatedAt:
                    FieldValue.serverTimestamp(),
                },
                { merge: true },
              );

              for (
                const participantId
                of room.participantIds
              ) {
                const participantQueueRef =
                  db.collection(
                    "instantChatUsers",
                  ).doc(participantId);

                transaction.set(
                  participantQueueRef,
                  {
                    status:
                      participantId === uid
                        ? "offline"
                        : "searching",
                    sessionId: null,
                    matchedUserId: null,
                    matchedAt: null,
                    updatedAt:
                      FieldValue.serverTimestamp(),
                  },
                  { merge: true },
                );
              }
            }
          }
        }

        transaction.delete(queueRef);
      },
    );

    return { success: true };
  },
);

exports.cleanupInstantChat = onSchedule(
  {
    schedule: "every 5 minutes",
    timeZone: "Australia/Melbourne",
    region: REGION,
    timeoutSeconds: 300,
    memory: "256MiB",
  },
  async () => {
    const now = Timestamp.now();

    const staleThreshold =
      Timestamp.fromMillis(
        Date.now() -
        QUEUE_STALE_SECONDS * 1000,
      );

    const staleQueueSnapshot = await db
      .collection("instantChatUsers")
      .where(
        "lastHeartbeatAt",
        "<",
        staleThreshold,
      )
      .limit(500)
      .get();

    if (!staleQueueSnapshot.empty) {
      const batch = db.batch();

      for (
        const document
        of staleQueueSnapshot.docs
      ) {
        const queue = document.data();

        if (queue.status === "searching") {
          batch.delete(
            document.ref,
          );
        }
      }

      await batch.commit();
    }

    const expiredRoomsSnapshot =
      await db.collection("instantChats")
        .where("status", "==", "active")
        .where("expiresAt", "<=", now)
        .limit(500)
        .get();

    if (!expiredRoomsSnapshot.empty) {
      const batch = db.batch();

      for (
        const roomDocument
        of expiredRoomsSnapshot.docs
      ) {
        const room = roomDocument.data();

        batch.set(
          roomDocument.ref,
          {
            status: "expired",
            endReason: "time_limit",
            endedAt:
              FieldValue.serverTimestamp(),
            updatedAt:
              FieldValue.serverTimestamp(),
          },
          { merge: true },
        );

        const participants =
          stringList(
            room.participantIds,
            2,
          );

        for (
          const participantId
          of participants
        ) {
          batch.set(
            db.collection(
              "instantChatUsers",
            ).doc(participantId),
            {
              status: "searching",
              sessionId: null,
              matchedUserId: null,
              matchedAt: null,
              updatedAt:
                FieldValue.serverTimestamp(),
            },
            { merge: true },
          );
        }
      }

      await batch.commit();
    }
  },
);
