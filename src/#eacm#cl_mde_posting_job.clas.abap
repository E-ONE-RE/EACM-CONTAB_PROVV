CLASS /eacm/cl_mde_posting_job DEFINITION
  PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    INTERFACES if_apj_dt_exec_object.
    INTERFACES if_apj_rt_exec_object.
  PRIVATE SECTION.
    "Limite per batch: selezioni da preparare e documenti da contabilizzare.
    CONSTANTS gc_max_requests TYPE i VALUE 300.
ENDCLASS.

CLASS /eacm/cl_mde_posting_job IMPLEMENTATION.
  METHOD if_apj_dt_exec_object~get_parameters.
    "Mantiene il catalogo/template esistente senza nuovi parametri.
    CLEAR et_parameter_def.
    CLEAR et_parameter_val.
  ENDMETHOD.

  METHOD if_apj_rt_exec_object~execute.
    NEW /eacm/cl_mde_posting_worker( )->run_pending(
      EXPORTING iv_max_requests = gc_max_requests
      IMPORTING ev_already_running = DATA(lv_already_running) ).

    SELECT SINGLE @abap_true FROM /eacm/job_mde
      WHERE status = 'I' OR status = 'W'
      INTO @DATA(lv_more_documents).
    SELECT SINGLE @abap_true FROM /eacm/mde_req
      WHERE status = 'I'
      INTO @DATA(lv_more_selections).
    IF lv_already_running = abap_true
       OR lv_more_documents = abap_true OR lv_more_selections = abap_true.
      TRY.
          /eacm/cl_mde_posting_request=>schedule_processing_job(
            iv_delay_seconds = 30 ).
        CATCH /eacm/cx_eacm_posting INTO DATA(lx_schedule).
          RAISE EXCEPTION TYPE cx_apj_rt_content
            EXPORTING previous = lx_schedule.
      ENDTRY.
    ENDIF.
  ENDMETHOD.
ENDCLASS.

