module.exports = {
  apps: [
    {
      name: 'jws-albarokah-portal',
      cwd: __dirname,
      script: './backend/dist/server.js',
      instances: 1,
      exec_mode: 'fork',
      autorestart: true,
      watch: false,
      max_memory_restart: '300M',
      env: {
        NODE_ENV: 'production',
        HOST: '127.0.0.1',
        PORT: 4000,
        DATA_DIR: '/opt/jws-portal-data',
        FRONTEND_DIST: `${__dirname}/frontend/dist`,
      },
      env_production: {
        NODE_ENV: 'production',
        HOST: '127.0.0.1',
        PORT: 4000,
        DATA_DIR: '/opt/jws-portal-data',
        FRONTEND_DIST: `${__dirname}/frontend/dist`,
      },
    },
  ],
};
