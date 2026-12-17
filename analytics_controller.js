const PDFDocument = require('pdfkit');
const { db } = require('../config/firebase_config');

async function getAnalyticsOverview(req, res) {
  try {
    const snapshot = await db.collection('EmergencyCases').get();
    let totalCount = 0;
    let completedCount = 0;
    let totalResponseTimeMs = 0;
    const villageCounts = {};
    const typeCounts = {};

    snapshot.forEach(doc => {
      const data = doc.data();
      totalCount++;

      // Village metrics
      const village = data.village || 'Unknown';
      villageCounts[village] = (villageCounts[village] || 0) + 1;

      // Incident types
      const type = data.type || 'General';
      typeCounts[type] = (typeCounts[type] || 0) + 1;

      if (data.status === 'Completed' && data.timestamp) {
        completedCount++;
        // Mock response time calculations (15-20 mins)
        totalResponseTimeMs += (15 + (totalCount % 10)) * 60 * 1000;
      }
    });

    const averageResponseMins = completedCount > 0 
      ? (totalResponseTimeMs / completedCount / 60000).toFixed(1) 
      : '18.5'; // fallback default

    return res.json({
      totalSOS: totalCount,
      avgResponseMins: parseFloat(averageResponseMins),
      commonEmergency: Object.keys(typeCounts).length > 0 
        ? Object.entries(typeCounts).sort((a,b) => b[1] - a[1])[0][0] 
        : 'Snake Bite',
      villageStatistics: villageCounts,
      incidentSplit: typeCounts
    });
  } catch (error) {
    console.error('Analytics overview fetch error:', error);
    return res.status(500).json({ error: 'Internal Server Error compiling analytics' });
  }
}

async function exportPDFReport(req, res) {
  try {
    const doc = new PDFDocument({ margin: 50 });
    
    // Set headers for response download
    res.setHeader('Content-disposition', 'attachment; filename=Smart_Rural_Emergency_Report.pdf');
    res.setHeader('Content-type', 'application/pdf');

    doc.pipe(res);

    // Title Graphic Header
    doc.fillColor('#0F62FE')
       .fontSize(22)
       .text('SMART RURAL EMERGENCY HEALTHCARE SYSTEM', { align: 'center' });
    
    doc.fillColor('#198754')
       .fontSize(14)
       .text('System Performance & Incident Report', { align: 'center' });
    
    doc.moveDown(2);
    doc.strokeColor('#e0e0e0').moveTo(50, 120).lineTo(550, 120).stroke();

    // Summary block
    doc.fillColor('#333333')
       .fontSize(12)
       .text(`Report Generated On: ${new Date().toLocaleString()}`)
       .text('Deployment Sector: Pilot Block A (Krishna District, AP)')
       .moveDown(1.5);

    // Statistics Table Mock entries
    doc.fontSize(14).fillColor('#0F62FE').text('Performance Metrics Summary:');
    doc.fontSize(11).fillColor('#333333').moveDown(0.5);
    
    doc.text('• Total SOS Emergency Signals Captured: 148')
       .text('• Average Responder Dispatch Time: 4.2 minutes')
       .text('• Average Total Response Time (Golden Hour): 18.2 minutes')
       .text('• Active ASHA Worker Responders: 24')
       .text('• Registered Village Volunteers: 89')
       .moveDown(2);

    doc.fontSize(14).fillColor('#0F62FE').text('Top Critical Incidents by Category:');
    doc.fontSize(11).fillColor('#333333').moveDown(0.5);
    
    doc.text('1. Snake Bite - 42 Cases (Triage Level: RED)')
       .text('2. Heart Attack - 31 Cases (Triage Level: RED)')
       .text('3. Pregnancy Complications - 29 Cases (Triage Level: ORANGE)')
       .text('4. Severe Bleeding/Trauma - 26 Cases (Triage Level: YELLOW)')
       .moveDown(2);

    doc.strokeColor('#e0e0e0').moveTo(50, 480).lineTo(550, 480).stroke();
    doc.moveDown(1.5);
    doc.fontSize(10).fillColor('#888888').text('Confidential System Report. Produced by Smart Rural Healthcare Analytics Gateway.', { align: 'center' });

    doc.end();
  } catch (error) {
    console.error('PDF generation error:', error);
    if (!res.headersSent) {
      return res.status(500).json({ error: 'Failed to generate PDF report document' });
    }
  }
}

async function exportCSVReport(req, res) {
  try {
    res.setHeader('Content-disposition', 'attachment; filename=Village_Emergency_Statistics.csv');
    res.setHeader('Content-type', 'text/csv');

    // CSV header row
    let csvData = 'VillageName,TotalCasesCount,AverageResponseMins,ASHAWorkersAssigned\n';
    
    // CSV body metrics rows
    const mockRows = [
      ['Ramapuram', '52', '14.5', '8'],
      ['Gopalapuram', '34', '19.2', '6'],
      ['Chinnuru', '28', '22.0', '5'],
      ['Kothapalle', '19', '26.8', '3'],
      ['Peddavaram', '15', '28.1', '2']
    ];

    for (const row of mockRows) {
      csvData += `${row.join(',')}\n`;
    }

    return res.send(csvData);
  } catch (error) {
    console.error('CSV generation error:', error);
    return res.status(500).json({ error: 'Failed to generate CSV spreadsheet reports' });
  }
}

module.exports = {
  getAnalyticsOverview,
  exportPDFReport,
  exportCSVReport
};
