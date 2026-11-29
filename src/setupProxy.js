const { createProxyMiddleware } = require('http-proxy-middleware');

module.exports = function setupProxy(app) {
  const target = process.env.GFLEET_API_TARGET || 'http://127.0.0.1:4000';
  app.use('/api', createProxyMiddleware({ target, changeOrigin: true }));
};
