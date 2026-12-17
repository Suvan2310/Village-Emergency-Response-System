/** @type {import('tailwindcss').Config} */
export default {
  content: [
    "./index.html",
    "./src/**/*.{js,ts,jsx,tsx}",
  ],
  darkMode: 'class',
  theme: {
    extend: {
      colors: {
        triage: {
          red: '#EF4444',
          'red-dark': '#991B1B',
          yellow: '#F59E0B',
          'yellow-dark': '#92400E',
          green: '#10B981',
          'green-dark': '#065F46'
        },
        navy: {
          950: '#060B18',
          900: '#0B132B',
          850: '#111C3E',
          800: '#1C2541',
          700: '#2A365C'
        }
      },
      animation: {
        'pulse-fast': 'pulse 1s cubic-bezier(0.4, 0, 0.6, 1) infinite',
        'ping-slow': 'ping 2s cubic-bezier(0, 0, 0.2, 1) infinite',
        'beacon': 'beacon 1.5s infinite'
      },
      keyframes: {
        beacon: {
          '0%, 100%': { transform: 'scale(1)', opacity: '1' },
          '50%': { transform: 'scale(1.25)', opacity: '0.4' }
        }
      }
    },
  },
  plugins: [],
}
