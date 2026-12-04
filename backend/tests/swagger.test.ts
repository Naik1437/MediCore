import { describe, expect, it } from 'vitest';
import request from 'supertest';
import { createApp } from '../src/app.js';

describe('OpenAPI documentation', () => {
  const app = createApp();
  it('serves the Swagger page and stylesheet', async () => {
    const docs = await request(app).get('/docs/');
    expect(docs.status).toBe(200);
    expect(docs.text).toContain('Swagger UI');
    const css = await request(app).get('/docs/swagger-ui.css');
    expect(css.status).toBe(200);
    expect(css.headers['content-type']).toContain('text/css');
  });

  it('serves the versioned documentation and OpenAPI JSON', async () => {
    const docs = await request(app).get('/api/v1/docs/');
    expect(docs.status).toBe(200);
    const response = await request(app).get('/api/v1/openapi.json');
    expect(response.status).toBe(200);
    expect(response.body.openapi).toMatch(/^3\./);
    expect(Object.keys(response.body.paths).length).toBeGreaterThan(0);
  });
});
