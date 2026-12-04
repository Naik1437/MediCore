import express from 'express';
import cors from 'cors';
import helmet from 'helmet';
import swaggerUi from 'swagger-ui-express';
import swaggerDocument from './docs/swagger.json' with { type: 'json' };

import { config } from './config/env.js';
import { requestIdMiddleware } from './middlewares/requestId.js';
import { errorHandler } from './middlewares/errorHandler.js';
import v1Router from './routes/v1/index.js';

export function createApp() {
  const app = express();

  // Security headers & CORS
  app.use(helmet());
  app.use(
    cors({
      origin: config.corsOrigin,
      credentials: true,
      methods: ['GET', 'POST', 'PUT', 'PATCH', 'DELETE', 'OPTIONS'],
      allowedHeaders: ['Content-Type', 'Authorization', 'x-request-id'],
    })
  );

  // Request parsing & identification
  app.use(express.json({ limit: '2mb' }));
  app.use(express.urlencoded({ extended: true }));
  app.use(requestIdMiddleware);

  // The static JSON import is copied into dist by TypeScript and fails startup
  // if the build omits the contract, instead of silently disabling the routes.
  const hostedContract = {
    ...swaggerDocument,
    servers: [{ url: '/api/v1', description: 'Current deployment' }, ...swaggerDocument.servers],
  };
  app.get(['/openapi.json', '/api/v1/openapi.json'], (_req, res) => res.json(hostedContract));
  app.use('/docs', swaggerUi.serve, swaggerUi.setup(hostedContract));
  app.use('/api/v1/docs', swaggerUi.serve, swaggerUi.setup(hostedContract));

  // API Version 1 Routes
  app.use(config.apiPrefix, v1Router);

  // Global Error Handler
  app.use(errorHandler);

  return app;
}

export default createApp;
