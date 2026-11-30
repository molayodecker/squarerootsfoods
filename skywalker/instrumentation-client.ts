import * as Sentry from "@sentry/nextjs";

Sentry.init({
  dsn: "https://138f714f02cfce3afe10d587bce0440e@o4510878360731648.ingest.us.sentry.io/4512519350321152",
  environment: process.env.NODE_ENV,
  tracesSampleRate: process.env.NODE_ENV === "development" ? 1.0 : 0.1,
  integrations: [
    Sentry.replayIntegration(),
    Sentry.feedbackIntegration({ colorScheme: "system" }),
    Sentry.consoleLoggingIntegration({ levels: ["error", "warn"] }),
  ],
  replaysSessionSampleRate: 0.1,
  replaysOnErrorSampleRate: 1.0,
});

export const onRouterTransitionStart = Sentry.captureRouterTransitionStart;
