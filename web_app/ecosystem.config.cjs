module.exports = {
  apps: [
    {
      name: 'jws-aljannah-portal',
      cwd: __dirname,
      script: './backend/dist/server.js',
      instances: 1,
      exec_mode: 'fork',
      autorestart: true,
      watch: false,
      max_memory_restart: '300M',
      env: {
        NODE_ENV: 'production',
        HOST: '0.0.0.0',
        PORT: 4000,
        DATA_DIR: '/opt/jws-portal-data',
        FRONTEND_DIST: `${__dirname}/frontend/dist`,
      },
      env_production: {
        NODE_ENV: 'production',
        HOST: '0.0.0.0',
        PORT: 4000,
        DATA_DIR: '/opt/jws-portal-data',
        FRONTEND_DIST: `${__dirname}/frontend/dist`,
      },
    },
  ],
};
